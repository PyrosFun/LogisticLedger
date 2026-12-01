local styles = data.raw["gui-style"].default

data:extend({
    {
        type = "custom-input",
        name = "logistic-ledger-inspect",
        key_sequence = "SHIFT + Z",
        consuming = "none",
        include_selected_prototype = true
    },
    {
        type = "shortcut",
        name = "logistic-ledger-toggle",
        action = "lua",
        toggleable = true,
        order = "l[logistic-ledger]",
        icon = "__logistic-ledger__/graphics/ledger-icon.png",
        icon_size = 64,
        small_icon = "__logistic-ledger__/graphics/ledger-icon.png",
        small_icon_size = 64
    },
    {
        type = "sprite",
        name = "logistic-ledger-icon",
        filename = "__logistic-ledger__/graphics/ledger-icon.png",
        size = 64,
        flags = { "gui-icon" }
    }
})

styles.logistic_ledger_network_button = {
    type = "button_style",
    parent = "list_box_item",
    horizontally_stretchable = "on",
    horizontally_squashable = "on"
}

styles.logistic_ledger_count_label = {
    type = "label_style",
    parent = "label",
    minimal_width = 72,
    horizontal_align = "right"
}

styles.logistic_ledger_share_bar = {
    type = "progressbar_style",
    parent = "progressbar",
    horizontally_stretchable = "on",
    minimal_width = 60
}
