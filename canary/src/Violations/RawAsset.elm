module Violations.RawAsset exposing (view)

import Html exposing (Html)
import Html.Attributes as Attr


view : Html msg
view =
    Html.img
        [ Attr.src "/images/definitely-missing.png"
        , Attr.href "/assets/gone.css"
        ]
        []
