-- Semua nilai numerik gesture dikurangi 35% dari default Hyprland.
-- (nilai boolean seperti invert/create_new/forever tidak diubah)
hl.config({
    gestures = {
        workspace_swipe_distance           = 195,  -- 300  - 35% (195)
        workspace_swipe_cancel_ratio       = 0.325, -- 0.50 - 35%
        workspace_swipe_min_speed_to_force = 20,   -- 30   - 35% (19.5)
        workspace_swipe_direction_lock_threshold = 6, -- 10 - 35% (6.5)
        close_max_timeout                  = 650,  -- 1000 - 35%
    },
})

-- Scroll dua jari seragam di semua aplikasi.
hl.config({
    input = {
        touchpad = {
            scroll_factor = 0.25,
        },
    },
})
