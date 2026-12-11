module Violations.StyleLaunder exposing (view)

import Element exposing (Element)
import Html.Attributes as Attr


view : Element msg
view =
    Element.el
        [ Element.htmlAttribute (Attr.style "margin-top" "13px") ]
        (Element.text "laundered")
