module Design.Tokens exposing
    ( Align(..), ColumnCount(..), Measure(..), Space(..)
    , button, card, cluster, column, columns, frame, h1, layout, link, p, page, row, sidebar, stack, textInput
    )

{-| The one module that chooses a style.

A page composes these functions and never writes a class. The vocabulary of the
design is the set of names this module exports, which is what makes the design
reviewable: an unused export is a lint error, and a name that exists is a claim
someone can trace from a page to a class to a rule.


## Why nothing here returns a class list

The extractor reads the syntax tree (ADR 0024). A literal list extracts;
`classes (a ++ b)`, `classes token`, and `classes (helper x)` extract nothing, so
sharing a `List Tailwind` between two call sites is how a class silently stops
reaching the stylesheet. Reuse therefore happens at the `Html` level — every
function takes children — which is the one shape the extractor and the compiler
agree on. `Factory.ClassesAreLiteral` enforces it, and it rejects a `case` that is
passed _to_ a helper: the `case` belongs directly inside the class list, which is
why the primitives below have no class-list helpers.


## The layout primitives

`stack`, `cluster`, `sidebar`, `columns` and `frame` are the arrangements every
page needs, borrowed from Every Layout and re-spelled with closed types. They give
back elm-ui's ergonomics (`column [ spacing 16 ]`) without its `Element` type:
each returns `Html msg`, so `Html.map`, `elm-form` and an icon library compose
normally.

**Their arguments are closed types, not `Theme.Spacing`, and that is load-bearing.**
`Tw.gap spacing` with `spacing` a _parameter_ is an application, and an application
extracts to nothing. Measured here: a `stack` taking `Theme.Spacing` rendered
`gap-4` for an argument of `S5`, and `gap-5` was never generated at all — Tailwind
dropped it silently. A `case` over `Space`, `Align`, `ColumnCount` or `Measure` has
one literal per branch, which the extractor reads and the rule accepts. A new step
is therefore a deliberate edit to this file, which is the point.


## The one raw class

`Tw.raw "max-w-shell"` is the only string class in the tree. The generated
`max_w` takes a numeric `Spacing` and has no constructor for a named container
width, so the name comes from `--container-shell` in `app/style.css` instead.
Check 11c allows `raw` only in this module, at most twice, and requires each
literal to be spelled exactly once anywhere in `src/` or `app/`. Both conditions
are `Factory.NoRawLiteralEscape`, which reads a name lookup table, so an
unqualified `raw` or an aliased `T.raw` is caught the same as `Tw.raw`.

@docs Align, ColumnCount, Measure, Space

@docs button, card, cluster, column, columns, frame, h1, layout, link, p, page, row, sidebar, stack, textInput

-}

import Html exposing (Html)
import Html.Attributes as Attr
import Html.Events as Events
import Tailwind as Tw exposing (classes)
import Tailwind.Breakpoints as Bp
import Tailwind.Theme as Theme


type Align
    = AlignStart
    | AlignCenter
    | AlignEnd


type Space
    = SpaceS0
    | SpaceS1
    | SpaceS2
    | SpaceS3
    | SpaceS4
    | SpaceS6
    | SpaceS8


type ColumnCount
    = OneColumn
    | TwoColumns
    | ThreeColumns
    | FourColumns


type Measure
    = MeasureProse
    | MeasureNarrow
    | MeasureWide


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


cluster : Align -> List (Html msg) -> Html msg
cluster align children =
    Html.div
        [ classes
            [ Tw.flex
            , Tw.flex_wrap
            , Tw.gap Theme.s3
            , case align of
                AlignStart ->
                    Tw.items_start

                AlignCenter ->
                    Tw.items_center

                AlignEnd ->
                    Tw.items_end
            ]
        ]
        children


row : List (Html msg) -> Html msg
row children =
    Html.div
        [ classes [ Tw.flex, Tw.flex_row, Tw.items_center, Tw.gap Theme.s3 ] ]
        children


stack : Space -> List (Html msg) -> Html msg
stack space children =
    Html.div
        [ classes
            [ Tw.flex
            , Tw.flex_col
            , case space of
                SpaceS0 ->
                    Tw.gap Theme.s0

                SpaceS1 ->
                    Tw.gap Theme.s1

                SpaceS2 ->
                    Tw.gap Theme.s2

                SpaceS3 ->
                    Tw.gap Theme.s3

                SpaceS4 ->
                    Tw.gap Theme.s4

                SpaceS6 ->
                    Tw.gap Theme.s6

                SpaceS8 ->
                    Tw.gap Theme.s8
            ]
        ]
        children


column : List (Html msg) -> Html msg
column children =
    stack SpaceS2 children


sidebar : Space -> List (Html msg) -> List (Html msg) -> Html msg
sidebar space aside children =
    Html.div
        [ classes
            [ Tw.flex
            , Tw.flex_col
            , Bp.lg [ Tw.flex_row, Tw.items_start ]
            , case space of
                SpaceS0 ->
                    Tw.gap Theme.s0

                SpaceS1 ->
                    Tw.gap Theme.s1

                SpaceS2 ->
                    Tw.gap Theme.s2

                SpaceS3 ->
                    Tw.gap Theme.s3

                SpaceS4 ->
                    Tw.gap Theme.s4

                SpaceS6 ->
                    Tw.gap Theme.s6

                SpaceS8 ->
                    Tw.gap Theme.s8
            ]
        ]
        [ Html.div [ classes [ Tw.flex_1, Tw.min_w Theme.s0 ] ] children
        , Html.aside [ classes [ Tw.w_full, Tw.shrink_0, Bp.lg [ Tw.w Theme.s64 ] ] ] aside
        ]


columns : ColumnCount -> List (Html msg) -> Html msg
columns count children =
    Html.div
        [ classes
            [ Tw.grid
            , Tw.gap Theme.s4
            , case count of
                OneColumn ->
                    Tw.grid_cols_1

                TwoColumns ->
                    Tw.grid_cols_2

                ThreeColumns ->
                    Tw.grid_cols_3

                FourColumns ->
                    Tw.grid_cols_4
            ]
        ]
        children


frame : Measure -> List (Html msg) -> Html msg
frame measure children =
    Html.div
        [ classes
            [ Tw.mx_auto
            , Tw.w_full
            , case measure of
                MeasureProse ->
                    Tw.max_w Theme.s96

                MeasureNarrow ->
                    Tw.max_w Theme.s64

                MeasureWide ->
                    Tw.max_w Theme.s80
            ]
        ]
        children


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
