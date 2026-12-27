#include "plugin.h"

#include <stdint.h>
#include <string.h>
#include <libxfce4panel/xfce-panel-plugin.h>

#include "config.h"
#include "log.h"
#include "nbfc.h"

#define NBFC_TRAY_MAX_FANS   256
#define NBFC_TRAY_ICON_FILE  DATA_DIR "/tray.ico"

static XfcePanelPlugin* NBFC_Tray_Plugin;
static GtkWidget*       NBFC_Tray_Popup;
static struct FanData   NBFC_Tray_Fans[NBFC_TRAY_MAX_FANS];
static bool             NBFC_Tray_ToggleSuppressed;
static GtkWidget*       NBFC_Tray_Image;

static void Fan_SliderChanged(GtkRange* range, gpointer user_data) {
  const int   fan = (int) (uintptr_t) user_data;
  const float val = gtk_range_get_value(range);

  NBFC_SetFanSpeed(fan, val, false, NULL);

  // Deactivating "Auto" emits "toggled", which would re-send the same speed
  // via Fan_ToggleChanged. Suppress: the slider change is the only request.
  NBFC_Tray_ToggleSuppressed = true;
  gtk_toggle_button_set_active(NBFC_Tray_Fans[fan].toggle, false);
  NBFC_Tray_ToggleSuppressed = false;
}

static void Fan_ToggleChanged(GtkToggleButton* button, gpointer user_data) {
  if (NBFC_Tray_ToggleSuppressed)
    return;

  const int   fan    = (int) (uintptr_t) user_data;
  const bool  active = gtk_toggle_button_get_active(button);
  const float speed  = active ? -1.0f :
    gtk_range_get_value(GTK_RANGE(NBFC_Tray_Fans[fan].slider));

  NBFC_SetFanSpeed(fan, speed, false, NULL);
}

static GtkWidget* Fan_CreateControls(int fan_index, float speed, bool auto_mode)
{
  GtkWidget* box;
  GtkWidget* slider;
  GtkWidget* check;
  const gpointer user_data = (gpointer) (uintptr_t) fan_index;

  box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 8);

  slider = gtk_scale_new_with_range(GTK_ORIENTATION_VERTICAL, 0, 100, 1);
  gtk_range_set_value(GTK_RANGE(slider), speed);
  gtk_scale_set_draw_value(GTK_SCALE(slider), TRUE);
  gtk_scale_set_value_pos(GTK_SCALE(slider), GTK_POS_TOP);
  gtk_widget_set_size_request(slider, 80, 200);

  check = gtk_check_button_new_with_label("Auto");
  gtk_toggle_button_set_active(GTK_TOGGLE_BUTTON(check), auto_mode);

  gtk_box_pack_start(GTK_BOX(box), slider, TRUE, TRUE, 0);
  gtk_box_pack_start(GTK_BOX(box), check, FALSE, FALSE, 0);

  g_signal_connect(
      slider,
      "value-changed",
      G_CALLBACK(Fan_SliderChanged),
      user_data
  );

  g_signal_connect(
      check,
      "toggled",
      G_CALLBACK(Fan_ToggleChanged),
      user_data
  );

  NBFC_Tray_Fans[fan_index].toggle = GTK_TOGGLE_BUTTON(check);
  NBFC_Tray_Fans[fan_index].slider = GTK_SCALE(slider);

  return box;
}

static GtkWidget* NBFC_Tray_CreatePopup(void)
{
  GtkWidget* box;
  GtkWidget* window = NULL;
  struct NBFC_ServiceInfo info;
  struct NBFC_Error error;

  if (NBFC_GetServiceStatus(&info, &error) != 0)
    return NULL;

  // Mirror the clock plugin's calendar popup: TOPLEVEL+UTILITY positions
  // correctly on XFCE 4.18 (Mint), unlike an override-redirect POPUP window.
  window = gtk_window_new(GTK_WINDOW_TOPLEVEL);
  gtk_window_set_type_hint(GTK_WINDOW(window), GDK_WINDOW_TYPE_HINT_UTILITY);
  gtk_window_set_decorated(GTK_WINDOW(window), FALSE);
  gtk_window_set_resizable(GTK_WINDOW(window), FALSE);
  gtk_window_set_skip_taskbar_hint(GTK_WINDOW(window), TRUE);
  gtk_window_set_skip_pager_hint(GTK_WINDOW(window), TRUE);
  gtk_window_set_keep_above(GTK_WINDOW(window), TRUE);
  gtk_window_stick(GTK_WINDOW(window));

  box = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 12);
  gtk_container_set_border_width(GTK_CONTAINER(box), 10);

  int fan_index = 0;
  for (int i = 0; i < info.fan_count; i++) {
    if (fan_index >= NBFC_TRAY_MAX_FANS) {
      WARN("Daemon reports more than %d fans; ignoring the rest", NBFC_TRAY_MAX_FANS);
      break;
    }

    gtk_box_pack_start(
        GTK_BOX(box),
        Fan_CreateControls(
            fan_index,
            (float) info.fans[i].requested_speed,
            info.fans[i].auto_mode
        ),
        TRUE, TRUE, 0
    );

    ++fan_index;
  }

  gtk_container_add(GTK_CONTAINER(window), box);

  NBFC_FreeServiceStatus(&info);
  return window;
}

static gboolean NBFC_Tray_PopupFocusOut(GtkWidget* widget, GdkEventFocus* event, gpointer _data)
{
  if (NBFC_Tray_Popup != NULL) {
    gtk_widget_destroy(NBFC_Tray_Popup);
    NBFC_Tray_Popup = NULL;
  }

  return FALSE;
}

static void NBFC_Tray_PopupDestroyed(GtkWidget* widget, gpointer _data) {
  NBFC_Tray_Popup = NULL;
}

static gboolean NBFC_Tray_ButtonPress(GtkWidget* widget, GdkEventButton* event, gpointer _data)
{
  if (event->button != 1)
    return FALSE;

  // Close the popup if it's open
  if (NBFC_Tray_Popup != NULL) {
    gtk_widget_destroy(NBFC_Tray_Popup);
    NBFC_Tray_Popup = NULL;
    return TRUE;
  }

  // Create new popup
  NBFC_Tray_Popup = NBFC_Tray_CreatePopup();
  if (! NBFC_Tray_Popup)
    return TRUE;

  g_signal_connect(
      NBFC_Tray_Popup,
      "focus-out-event",
      G_CALLBACK(NBFC_Tray_PopupFocusOut),
      NULL
  );

  g_signal_connect(
      NBFC_Tray_Popup,
      "destroy",
      G_CALLBACK(NBFC_Tray_PopupDestroyed),
      NULL
  );

  // xfce_panel_plugin_popup_window() is 4.19+ only; position_widget() works on 4.18 (Mint) too.
  gint x, y;
  xfce_panel_plugin_position_widget(NBFC_Tray_Plugin, NBFC_Tray_Popup, widget, &x, &y);
  gtk_window_move(GTK_WINDOW(NBFC_Tray_Popup), x, y);
  gtk_widget_show_all(NBFC_Tray_Popup);
  gtk_widget_grab_focus(NBFC_Tray_Popup);
  return TRUE;
}

static GdkPixbuf* NBFC_Tray_LoadIcon(gint size) {
  GError* error = NULL;
  GdkPixbuf* pixbuf = gdk_pixbuf_new_from_file_at_size(
      NBFC_TRAY_ICON_FILE, size, size, &error);
  if (! pixbuf) {
    WARN("Failed to load icon %s: %s", NBFC_TRAY_ICON_FILE, error ? error->message : "unknown error");
    if (error)
      g_error_free(error);
  }

  return pixbuf;
}

static gboolean NBFC_Tray_SizeChanged(XfcePanelPlugin* plugin, gint size, gpointer _data) {
  GdkPixbuf* pixbuf = NBFC_Tray_LoadIcon(size);

  gtk_image_set_from_pixbuf(GTK_IMAGE(NBFC_Tray_Image), pixbuf);
  if (pixbuf)
    g_object_unref(pixbuf);

  return FALSE;
}

static GtkWidget* NBFC_Tray_GetIcon(void) {
  gint width, height;
  gint size = xfce_panel_plugin_get_size(NBFC_Tray_Plugin);

  if (size <= 0) {
    gtk_icon_size_lookup(GTK_ICON_SIZE_BUTTON, &width, &height);
    size = width;
  }

  GdkPixbuf* pixbuf = NBFC_Tray_LoadIcon(size);
  GtkWidget* image = gtk_image_new_from_pixbuf(pixbuf);
  if (pixbuf)
    g_object_unref(pixbuf);

  return image;
}

void NBFC_Tray_Construct(XfcePanelPlugin* plugin)
{
  NBFC_Tray_Plugin     = plugin;
  GtkWidget* event_box = gtk_event_box_new();
  NBFC_Tray_Image      = NBFC_Tray_GetIcon();

  gtk_container_add(GTK_CONTAINER(event_box), NBFC_Tray_Image);
  gtk_container_add(GTK_CONTAINER(plugin), event_box);

  g_signal_connect(
      event_box,
      "button-press-event",
      G_CALLBACK(NBFC_Tray_ButtonPress),
      NULL
  );

  g_signal_connect(
      plugin,
      "size-changed",
      G_CALLBACK(NBFC_Tray_SizeChanged),
      NULL
  );

  gtk_widget_show_all(GTK_WIDGET(NBFC_Tray_Plugin));
}

/*
 * Module entry point for xfce4-panel >= 4.20 (GTypeModule-based API).
 * Panels <= 4.18 dlopen the legacy xfce_panel_module_construct entry
 * generated by XFCE_PANEL_PLUGIN_REGISTER() below; 4.20+ dlopen
 * xfce_panel_module_init(). Exporting both keeps one binary working
 * across both API generations.
 */
static void NBFC_Tray_Realize (GtkWidget *widget, gpointer data)
{
  NBFC_Tray_Construct (XFCE_PANEL_PLUGIN (widget));
}

static void NBFC_Tray_TypeInit (GTypeInstance *instance, gpointer klass)
{
  g_signal_connect (instance, "realize",
                    G_CALLBACK (NBFC_Tray_Realize), NULL);
}

G_MODULE_EXPORT GType xfce_panel_module_init (GTypeModule *type_module,
                                              gboolean *make_resident)
{
  static const GTypeInfo type_info = {
    sizeof (XfcePanelPluginClass),
    NULL,
    NULL,
    NULL,
    NULL,
    NULL,
    sizeof (XfcePanelPlugin),
    0,
    (GInstanceInitFunc) NBFC_Tray_TypeInit,
    NULL
  };

  if (make_resident != NULL)
    *make_resident = FALSE;

  return g_type_module_register_type (type_module, XFCE_TYPE_PANEL_PLUGIN,
                                       "NBFCPanelPlugin", &type_info, 0);
}

XFCE_PANEL_PLUGIN_REGISTER(NBFC_Tray_Construct)
