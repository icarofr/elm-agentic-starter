module Violations.Style exposing (view)

import Html exposing (Html)
import Html.Attributes as Attr


view : Html msg
view =
    Html.div
        [ Attr.style "margin-top" "13px"
        , Attr.class "card--elevated"
        ]
        []
