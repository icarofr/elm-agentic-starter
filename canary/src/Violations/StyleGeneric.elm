module Violations.StyleGeneric exposing (view)

import Element exposing (Element)
import Html.Attributes as Attr


view : Element msg
view =
    Element.el
        [ Element.htmlAttribute (Attr.attribute "class" "card--elevated") ]
        (Element.text "generic")
