data:extend({
    {
        type = "bool-setting",
        name = "logistic-ledger-show-button",
        setting_type = "runtime-per-user",
        default_value = true,
        order = "a"
    },
    {
        type = "bool-setting",
        name = "logistic-ledger-show-hud",
        setting_type = "runtime-per-user",
        default_value = true,
        order = "ab"
    },
    {
        type = "int-setting",
        name = "logistic-ledger-refresh-interval",
        setting_type = "runtime-per-user",
        default_value = 2,
        minimum_value = 0,
        maximum_value = 60,
        order = "b"
    },
    {
        type = "bool-setting",
        name = "logistic-ledger-include-personal",
        setting_type = "runtime-per-user",
        default_value = false,
        order = "c"
    }
})
