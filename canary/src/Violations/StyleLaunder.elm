module Violations.StyleLaunder exposing (view)

import Html exposing (Html)
import Html.Attributes as Attr


laundered : Html.Attribute msg
laundered =
    Attr.style "margin-top" "13px"


view : Html msg
view =
    Html.div
        [ Attr.attribute "style" "color: red" ]
        [ Html.span [ laundered ] [ Html.text "laundered" ] ]
