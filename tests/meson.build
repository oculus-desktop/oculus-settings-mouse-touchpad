# Built only for `meson test`
src = meson.project_source_root() / 'src'

# Settings are kept in memory, and there is no device service to reach
test_env = environment()
test_env.set('GSETTINGS_BACKEND', 'memory')
test_env.set('DBUS_SYSTEM_BUS_ADDRESS', 'unix:path=/nonexistent')

test('pages', executable(
        'test-pages',
        'PagesTest.vala',
        icon_res,
        src / 'Plug.vala',
        src / 'Views' / 'Clicking.vala',
        src / 'Views' / 'Mouse.vala',
        src / 'Views' / 'PointingStick.vala',
        src / 'Views' / 'Pointing.vala',
        src / 'Views' / 'Touchpad.vala',
        src / 'Views' / 'Gestures.vala',
        config_file,
        dependencies: [
            dependency('glib-2.0'),
            dependency('gio-2.0'),
            dependency('gobject-2.0'),
            dependency('gmodule-2.0'),
            dependency('granite-7'),
            dependency('gtk4'),
            dependency('libxml-2.0'),
            dependency('oculusdevices-1'),
            switchboard_dep
        ],
        build_by_default: false,
    ),
    env: test_env,
)
