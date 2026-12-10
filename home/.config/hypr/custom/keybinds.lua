
-- Tutup lid: kunci sesi + matikan layar, TANPA suspend.
-- s2idle di mesin ini hang saat resume. Suspend sudah dimatikan di
-- /etc/systemd/sleep.conf.d dan /etc/systemd/logind.conf.d.
hl.bind("switch:on:Lid Switch", hl.dsp.exec_cmd("loginctl lock-session"),
        { locked = true, description = "Lid · lock session" })
hl.bind("switch:on:Lid Switch", hl.dsp.exec_cmd("hyprctl dispatch dpms off"),
        { locked = true, description = "Lid · screen off" })
hl.bind("switch:off:Lid Switch", hl.dsp.exec_cmd("hyprctl dispatch dpms on"),
        { locked = true, description = "Lid · screen on" })
