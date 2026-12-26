// Every page driven through its controls, checking what reaches the settings and what comes back from them

static void collect (Gtk.Widget root, Type type, GenericArray<Gtk.Widget> found) {
    if (root.get_type ().is_a (type)) {
        found.add (root);
    }

    for (var child = root.get_first_child (); child != null; child = child.get_next_sibling ()) {
        collect (child, type, found);
    }
}

static GenericArray<Gtk.Widget> all (Gtk.Widget root, Type type) {
    var found = new GenericArray<Gtk.Widget> ();
    collect (root, type, found);
    return found;
}

static Gtk.CheckButton check (Gtk.Widget root, string label) {
    var widgets = all (root, typeof (Gtk.CheckButton));
    foreach (unowned var widget in widgets.data) {
        if (((Gtk.CheckButton) widget).label == label) {
            return (Gtk.CheckButton) widget;
        }
    }
    error ("No check button “%s”", label);
}

static Gtk.CheckButton check_with_target (Gtk.Widget root, string action, Variant target) {
    var widgets = all (root, typeof (Gtk.CheckButton));
    foreach (unowned var widget in widgets.data) {
        var button = (Gtk.CheckButton) widget;
        if (button.action_name == action && button.get_action_target_value ().equal (target)) {
            return button;
        }
    }
    error ("No check button for %s %s", action, target.print (false));
}

static void settle () {
    while (MainContext.default ().iteration (false)) {}
}

// Actions and animations only work for widgets in a window
static void show (Gtk.Widget page) {
    var window = new Gtk.Window () {
        child = page
    };
    window.present ();
    settle ();
}

// The pages write to the desktop's own settings: each case starts from the defaults
static void reset_settings () {
    string[] ids = {
        "org.gnome.desktop.a11y.keyboard",
        "org.gnome.desktop.a11y.mouse",
        "org.gnome.desktop.interface",
        "org.gnome.desktop.peripherals.mouse",
        "org.gnome.desktop.peripherals.pointingstick",
        "org.gnome.desktop.peripherals.touchpad",
        "io.elementary.desktop.wm.gestures"
    };
    foreach (unowned var id in ids) {
        var settings = new Settings (id);
        foreach (var key in settings.settings_schema.list_keys ()) {
            settings.reset (key);
        }
    }
}

static void set_up (void* fixture) {
    reset_settings ();
}

static void tear_down (void* fixture) {
    foreach (unowned var window in Gtk.Window.list_toplevels ()) {
        ((Gtk.Window) window).destroy ();
    }
    settle ();
    reset_settings ();
}

static void clicking () {
    var page = new MouseTouchpad.ClickingView ();
    show (page);
    var a11y = new Settings ("org.gnome.desktop.a11y.mouse");
    var mouse = new Settings ("org.gnome.desktop.peripherals.mouse");
    var desktop = new Settings ("org.gnome.desktop.interface");
    var switches = all (page, typeof (Gtk.Switch));
    // Dwell click, long press, middle click paste
    var dwell = (Gtk.Switch) switches[0];
    var hold = (Gtk.Switch) switches[1];
    var paste = (Gtk.Switch) switches[2];
    var spins = all (page, typeof (Gtk.SpinButton));
    var dwell_spin = (Gtk.SpinButton) spins[0];
    var hold_spin = (Gtk.SpinButton) spins[1];

    assert_false (dwell_spin.get_parent ().sensitive);
    dwell.active = true;
    settle ();
    assert_true (a11y.get_boolean ("dwell-click-enabled"));
    assert_true (dwell_spin.get_parent ().sensitive);

    a11y.set_double ("dwell-time", 2.0);
    settle ();
    assert_cmpfloat (dwell_spin.value, EQ, 2.0);
    assert_cmpstr (dwell_spin.text, EQ, "2.0 seconds");

    assert_false (hold_spin.get_parent ().sensitive);
    hold.active = true;
    hold_spin.value = 1.5;
    settle ();
    assert_true (a11y.get_boolean ("secondary-click-enabled"));
    assert_cmpfloat (a11y.get_double ("secondary-click-time"), EQ, 1.5);
    assert_true (hold_spin.get_parent ().sensitive);
    assert_cmpstr (hold_spin.text, EQ, "1.5 seconds");

    var buttons = all (page, typeof (Gtk.CheckButton));
    var right = (Gtk.CheckButton) buttons[0];
    foreach (unowned var button in buttons.data) {
        if (button.tooltip_text == "Right") {
            right = (Gtk.CheckButton) button;
        }
    }
    right.active = true;
    settle ();
    assert_true (mouse.get_boolean ("left-handed"));

    var before = desktop.get_boolean ("gtk-enable-primary-paste");
    paste.activate ();
    var deadline = get_monotonic_time () + 5 * TimeSpan.SECOND;
    while (desktop.get_boolean ("gtk-enable-primary-paste") == before) {
        assert_true (get_monotonic_time () < deadline);
        MainContext.default ().iteration (false);
    }
}

static void mouse () {
    var settings = new Settings ("org.gnome.desktop.peripherals.mouse");
    settings.set_enum ("accel-profile", 1);
    var page = new MouseTouchpad.MouseView ();
    assert_true (check (page, "None").active);

    check (page, "Adaptive").active = true;
    settle ();
    assert_cmpint (settings.get_enum ("accel-profile"), EQ, 2);
    check (page, "Hardware default").active = true;
    settle ();
    assert_cmpint (settings.get_enum ("accel-profile"), EQ, 0);
    check (page, "None").active = true;
    settle ();
    assert_cmpint (settings.get_enum ("accel-profile"), EQ, 1);

    var scale = (Gtk.Scale) all (page, typeof (Gtk.Scale))[0];
    scale.adjustment.value = 0.5;
    var natural = (Gtk.Switch) all (page, typeof (Gtk.Switch))[0];
    natural.active = !natural.active;
    settle ();
    assert_cmpfloat (settings.get_double ("speed"), EQ, 0.5);
    assert_true (settings.get_boolean ("natural-scroll") == natural.active);

    // Each saved profile is the one selected when the page opens
    settings.set_enum ("accel-profile", 2);
    assert_true (check (new MouseTouchpad.MouseView (), "Adaptive").active);
    settings.set_enum ("accel-profile", 0);
    assert_true (check (new MouseTouchpad.MouseView (), "Hardware default").active);
}

static void pointing_stick () {
    var settings = new Settings ("org.gnome.desktop.peripherals.pointingstick");
    var page = new MouseTouchpad.PointingStickView ();
    show (page);
    var held = new Variant.string ("on-button-down");

    check_with_target (page, "pointingstick.scroll-method", held).activate ();
    check_with_target (page, "pointingstick.accel-profile", new Variant.string ("flat")).activate ();
    ((Gtk.Scale) all (page, typeof (Gtk.Scale))[0]).adjustment.value = -0.4;
    settle ();
    assert_cmpstr (settings.get_string ("scroll-method"), EQ, "on-button-down");
    assert_cmpstr (settings.get_string ("accel-profile"), EQ, "flat");
    assert_cmpfloat_with_epsilon (settings.get_double ("speed"), -0.4, 0.001);
}

static void pointing () {
    var keyboard = new Settings ("org.gnome.desktop.a11y.keyboard");
    var desktop = new Settings ("org.gnome.desktop.interface");
    var page = new MouseTouchpad.PointingView ();
    show (page);
    var switches = all (page, typeof (Gtk.Switch));
    var reveal = (Gtk.Switch) switches[0];
    var keypad = (Gtk.Switch) switches[1];
    var speed = (Gtk.Scale) all (page, typeof (Gtk.Scale))[0];

    assert_false (speed.sensitive);
    keypad.active = true;
    reveal.active = true;
    speed.adjustment.value = 300;
    check_with_target (page, "pointing.cursor-size", new Variant.int32 (48)).activate ();
    settle ();
    assert_true (speed.sensitive);
    assert_true (keyboard.get_boolean ("mousekeys-enable"));
    assert_cmpint (keyboard.get_int ("mousekeys-max-speed"), EQ, 300);
    assert_true (desktop.get_boolean ("locate-pointer"));
    assert_cmpint (desktop.get_int ("cursor-size"), EQ, 48);
}

static void touchpad_tapping () {
    var settings = new Settings ("org.gnome.desktop.peripherals.touchpad");
    settings.set_boolean ("tap-to-click", false);
    settings.set_boolean ("tap-and-drag", true);
    var page = new MouseTouchpad.TouchpadView ();
    show (page);
    var tap = check (page, "Tap to click");
    var drag = check (page, "Double-tap and move to drag");
    var lock_drag = check (page, "Continue dragging if the finger is only lifted briefly");

    // Dragging by tapping needs tapping, and holding the drag needs both
    assert_false (drag.sensitive);
    assert_false (lock_drag.sensitive);
    tap.active = true;
    settle ();
    assert_true (settings.get_boolean ("tap-to-click"));
    assert_true (drag.sensitive);
    assert_true (lock_drag.sensitive);
    drag.active = false;
    settle ();
    assert_false (lock_drag.sensitive);

    var mouse = check (page, "When mouse is connected");
    mouse.active = true;
    settle ();
    assert_cmpstr (settings.get_string ("send-events"), EQ, "disabled-on-external-mouse");
    mouse.active = false;
    settle ();
    assert_cmpstr (settings.get_string ("send-events"), EQ, "enabled");
    settings.set_string ("send-events", "disabled-on-external-mouse");
    settle ();
    assert_true (mouse.active);

    check (page, "While typing").active = false;
    check_with_target (page, "touchpad.click-method", new Variant.string ("areas")).activate ();
    settle ();
    assert_false (settings.get_boolean ("disable-while-typing"));
    assert_cmpstr (settings.get_string ("click-method"), EQ, "areas");
}

// The scroll choices are the pictured buttons without a label or an action: two-finger, then edge
static GenericArray<Gtk.Widget> scroll_radios (Gtk.Widget page) {
    var radios = new GenericArray<Gtk.Widget> ();
    var widgets = all (page, typeof (Gtk.CheckButton));
    foreach (unowned var widget in widgets.data) {
        var button = (Gtk.CheckButton) widget;
        if (button.action_name == null && button.label == null) {
            radios.add (button);
        }
    }
    assert_cmpint (radios.length, EQ, 2);
    return radios;
}

static void touchpad_scrolling () {
    var settings = new Settings ("org.gnome.desktop.peripherals.touchpad");
    settings.set_boolean ("edge-scrolling-enabled", true);
    settings.set_boolean ("two-finger-scrolling-enabled", false);
    var radios = scroll_radios (new MouseTouchpad.TouchpadView ());
    assert_true (((Gtk.CheckButton) radios[1]).active);

    ((Gtk.CheckButton) radios[0]).active = true;
    settle ();
    assert_true (settings.get_boolean ("two-finger-scrolling-enabled"));
    assert_false (settings.get_boolean ("edge-scrolling-enabled"));
    ((Gtk.CheckButton) radios[1]).active = true;
    settle ();
    assert_true (settings.get_boolean ("edge-scrolling-enabled"));
    assert_false (settings.get_boolean ("two-finger-scrolling-enabled"));

    // Scrolling turned off elsewhere leaves neither chosen
    settings.set_boolean ("edge-scrolling-enabled", false);
    var off = scroll_radios (new MouseTouchpad.TouchpadView ());
    assert_false (((Gtk.CheckButton) off[0]).active);
    assert_false (((Gtk.CheckButton) off[1]).active);
}

static void gestures () {
    var settings = new Settings ("io.elementary.desktop.wm.gestures");
    settings.set_string ("three-finger-swipe-up", "toggle-maximized");
    var page = new MouseTouchpad.GesturesView ();
    var combos = all (page, typeof (Gtk.ComboBoxText));
    assert_cmpint (combos.length, EQ, 6);
    assert_cmpstr (((Gtk.ComboBoxText) combos[2]).active_id, EQ, "toggle-maximized");

    ((Gtk.ComboBoxText) combos[0]).active_id = "switch-windows";
    ((Gtk.ComboBoxText) combos[5]).active_id = "zoom";
    settle ();
    assert_cmpstr (settings.get_string ("three-finger-swipe-horizontal"), EQ, "switch-windows");
    assert_cmpstr (settings.get_string ("four-finger-pinch"), EQ, "zoom");
}

static void plug () {
    var module = Module.open (null, ModuleFlags.LAZY);
    var plug = (MouseTouchpad.Plug) get_plug (module);
    var widget = (Gtk.Paned) plug.get_widget ();
    assert_true (plug.get_widget () == widget);
    var stack = (Gtk.Stack) widget.end_child;

    // Every address Settings can open leads to a page that exists
    foreach (var entry in plug.supported_settings.entries) {
        if (entry.value != null) {
            assert_nonnull (stack.get_child_by_name (entry.value));
        }
    }

    plug.search_callback ("gestures");
    assert_cmpstr (stack.visible_child_name, EQ, "gestures");

    var loop = new MainLoop ();
    plug.search.begin ("", (obj, res) => {
        var results = plug.search.end (res);
        assert_cmpstr (results["Mouse & Touchpad → Touchpad → Tap to click"], EQ, "touchpad");
        foreach (var page in results.values) {
            assert_nonnull (stack.get_child_by_name (page));
        }
        loop.quit ();
    });
    loop.run ();
}

public static int main (string[] args) {
    if (!Gtk.init_check ()) {
        return 77;
    }

    // The gesture settings belong to the window manager, which a build machine may not have
    if (SettingsSchemaSource.get_default ().lookup ("io.elementary.desktop.wm.gestures", true) == null) {
        return 77;
    }

    Test.init (ref args);
    Log.set_always_fatal (LogLevelFlags.LEVEL_ERROR | LogLevelFlags.LEVEL_CRITICAL);
    Granite.init ();
    var pages = new TestSuite ("pages");
    pages.add (new TestCase ("clicking", set_up, (fixture) => clicking (), tear_down));
    pages.add (new TestCase ("mouse", set_up, (fixture) => mouse (), tear_down));
    pages.add (new TestCase ("pointing-stick", set_up, (fixture) => pointing_stick (), tear_down));
    pages.add (new TestCase ("pointing", set_up, (fixture) => pointing (), tear_down));
    pages.add (new TestCase ("touchpad-tapping", set_up, (fixture) => touchpad_tapping (), tear_down));
    pages.add (new TestCase ("touchpad-scrolling", set_up, (fixture) => touchpad_scrolling (), tear_down));
    pages.add (new TestCase ("gestures", set_up, (fixture) => gestures (), tear_down));
    pages.add (new TestCase ("plug", set_up, (fixture) => plug (), tear_down));
    TestSuite.get_root ().add_suite ((owned) pages);
    return Test.run ();
}
