-- Semua aplikasi harus terasa seperti Zen Browser (acuan faktor 0.25).
--
-- Non-Chromium (GTK/Qt/Firefox) memakai faktor global 0.25 dari
-- custom/input.lua. Chromium/Electron membesarkan delta sumbu ~5.3x,
-- jadi faktornya 0.25 x 0.19 = 0.0475 agar rasanya setara.
hl.window_rule({
    name    = "chromium-touchpad-scroll",
    enabled = false, -- aturan bawaan 0.19 dimatikan, diganti di bawah
})

-- Settings (quickshell/Qt): faktor 1.2.
hl.window_rule({
    name  = "quickshell-touchpad-scroll",
    match = { class = "^org\\.quickshell$" },

    scroll_touchpad = 1.2,
})

hl.window_rule({
    name  = "chromium-electron-touchpad-scroll",
    match = { class = "^(google-chrome|chrome-.*|chromium|microsoft-edge|brave-browser|discord|vesktop|code|code-oss|docker-desktop|spotify|helium|net\\.imput\\.helium|thorium|antigravity|antigravity-ide)$" },

    scroll_touchpad = 0.0475, -- setara Zen (0.25 x 0.19)
})

-- OpenCode Desktop: 150% lebih cepat dari nilai setara Zen.
hl.window_rule({
    name  = "opencode-touchpad-scroll",
    match = { class = "^ai\\.opencode\\.desktop$" },

    scroll_touchpad = 0.1188, -- 0.0475 + 150%
})
