module Design.Tokens exposing (button, card, column, h1, layout, link, p, page, row, textInput)

{-|

@docs button, card, column, h1, layout, link, p, page, row, textInput

-}

import Element exposing (Element)
import Element.Background as Background
import Element.Border as Border
import Element.Font as Font
import Element.Input as Input
import Html exposing (Html)


h1Size : Int
h1Size =
    32


layout : Element msg -> Html msg
layout body =
    Element.layout
        [ Font.family [ Font.sansSerif ]
        , Font.size 16
        , Font.color ink
        , Background.color paper
        ]
        body


page : List (Element msg) -> Element msg
page children =
    Element.column
        [ Element.width Element.fill
        , Element.spacing 24
        , Element.padding 32
        ]
        children


h1 : String -> Element msg
h1 text =
    Element.el [ Font.size h1Size, Font.bold ] (Element.text text)


p : String -> Element msg
p text =
    Element.paragraph [] [ Element.text text ]


row : List (Element msg) -> Element msg
row =
    Element.row [ Element.spacing 12, Element.width Element.fill ]


column : List (Element msg) -> Element msg
column =
    Element.column [ Element.spacing 8, Element.width Element.fill ]


card : List (Element msg) -> Element msg
card children =
    Element.column
        [ Element.width Element.fill
        , Element.spacing 8
        , Element.padding 16
        , Border.width 1
        , Border.rounded 8
        , Border.color (Element.rgb255 0xE5 0xE7 0xEB)
        ]
        children


link : { label : String, path : List String } -> Element msg
link config =
    Element.link
        [ Font.color ink ]
        { url = "/" ++ String.join "/" config.path
        , label = Element.text config.label
        }


button : msg -> String -> Element msg
button onPress label =
    Input.button
        [ Element.paddingXY 16 8
        , Border.rounded 6
        , Element.mouseOver [ Background.color (Element.rgb255 0x37 0x41 0x51) ]
        , Background.color ink
        , Font.color paper
        ]
        { onPress = Just onPress
        , label = Element.text label
        }


textInput :
    { onChange : String -> msg
    , text : String
    , label : String
    }
    -> Element msg
textInput config =
    Input.text
        [ Element.padding 8
        , Border.width 1
        , Border.rounded 6
        , Border.color (Element.rgb255 0xD1 0xD5 0xDB)
        ]
        { onChange = config.onChange
        , text = config.text
        , placeholder = Nothing
        , label = Input.labelAbove [] (Element.text config.label)
        }


ink : Element.Color
ink =
    Element.rgb255 0x11 0x18 0x27


paper : Element.Color
paper =
    Element.rgb255 0xFF 0xFF 0xFF
