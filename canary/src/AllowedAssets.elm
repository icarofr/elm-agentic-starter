module AllowedAssets exposing (view)

import Html exposing (Html)
import Html.Attributes as Attr
import UrlPath


view : Html msg
view =
    Html.div []
        [ Html.a [ Attr.href "/account" ] [ Html.text "Account" ]
        , Html.text (UrlPath.toAbsolute (UrlPath.join [ "images", "icon-png.png" ]))
        , Html.text "/images/not-an-attribute.png"
        ]
