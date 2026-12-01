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
        icon = "__base__/graphics/icons/logistic-robot.png",
        icon_size = 64,
        small_icon = "__base__/graphics/icons/logistic-robot.png",
        small_icon_size = 64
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
