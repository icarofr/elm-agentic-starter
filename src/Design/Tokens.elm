module Design.Tokens exposing (button, card, column, h1, layout, link, p, page, row, textInput)

{-| The one module that chooses a style.

A page composes these functions and never writes a class. A class list cannot be
spliced or shared — `classes (a ++ b)` and `classes token` extract to nothing —
so reuse happens at the `Html` level, which is why every function here takes
children rather than exposing reusable class lists.

`Tw.raw "max-w-shell"` below is the one string class in the tree. The generated
`max_w` takes a numeric `Spacing` and has no constructor for a named container
width, so the name comes from `--container-shell` in `app/style.css` instead. It
is here rather than inline because check 11c allows two `Tw.raw` uses, both in
this module. See ADR 0024 for the extractor contract and ADR 0006 for the
substrate.

@docs button, card, column, h1, layout, link, p, page, row, textInput

-}

import Html exposing (Html)
import Html.Attributes as Attr
import Html.Events as Events
import Tailwind as Tw exposing (classes)
import Tailwind.Breakpoints as Bp
import Tailwind.Theme as Theme


layout : List (Html msg) -> Html msg
layout children =
    Html.main_
        [ classes [ Tw.min_h_screen, Tw.bg_simple Theme.canvas, Tw.text_simple Theme.ink ] ]
        children


page : List (Html msg) -> Html msg
page children =
    Html.div
        [ classes
            [ Tw.raw "max-w-shell"
            , Tw.mx_auto
            , Tw.w_full
            , Tw.py Theme.s12
            , Tw.flex
            , Tw.flex_col
            , Tw.gap Theme.s6
            ]
        ]
        children


h1 : String -> Html msg
h1 label =
    Html.h1 [ classes [ Tw.text_3xl, Tw.font_bold, Tw.text_simple Theme.ink ] ] [ Html.text label ]


p : String -> Html msg
p body =
    Html.p [ classes [ Tw.text_simple Theme.ink_soft, Tw.leading_relaxed ] ] [ Html.text body ]


row : List (Html msg) -> Html msg
row children =
    Html.div [ classes [ Tw.flex, Tw.flex_row, Tw.items_center, Tw.gap Theme.s3 ] ] children


column : List (Html msg) -> Html msg
column children =
    Html.div [ classes [ Tw.flex, Tw.flex_col, Tw.gap Theme.s2 ] ] children


card : List (Html msg) -> Html msg
card children =
    Html.div
        [ classes
            [ Tw.flex
            , Tw.flex_col
            , Tw.gap Theme.s2
            , Tw.p Theme.s4
            , Tw.bg_simple Theme.canvas
            , Tw.rounded_card
            , Tw.ring_1
            , Tw.ring_simple Theme.line
            ]
        ]
        children


link : { label : String, path : List String } -> Html msg
link config =
    Html.a
        [ Attr.href ("/" ++ String.join "/" config.path)
        , classes [ Tw.text_simple Theme.accent, Tw.underline, Tw.font_medium ]
        ]
        [ Html.text config.label ]


button : msg -> String -> Html msg
button onPress label =
    Html.button
        [ Events.onClick onPress
        , classes
            [ Tw.px Theme.s4
            , Tw.py Theme.s2
            , Tw.rounded_control
            , Tw.bg_simple Theme.accent
            , Tw.text_simple Theme.on_accent
            , Tw.font_medium
            , Bp.hover [ Tw.bg_simple Theme.accent_hover ]
            ]
        ]
        [ Html.text label ]


textInput :
    { onChange : String -> msg
    , text : String
    , label : String
    }
    -> Html msg
textInput config =
    Html.label
        [ classes [ Tw.flex, Tw.flex_col, Tw.gap Theme.s1, Tw.text_sm, Tw.font_medium ] ]
        [ Html.text config.label
        , Html.input
            [ Attr.value config.text
            , Events.onInput config.onChange
            , classes
                [ Tw.p Theme.s2
                , Tw.rounded_control
                , Tw.ring_1
                , Tw.ring_simple Theme.line_strong
                , Tw.bg_simple Theme.canvas
                ]
            ]
            []
        ]
