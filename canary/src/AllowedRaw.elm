module AllowedRaw exposing (view, width)

{-|

@docs view, width

-}

import Html exposing (Html)
import Tailwind as Tw exposing (Tailwind, raw)


{-| `raw` is imported and in scope, but this binding is the caller's own.

A rule that matched the text `raw`, or that counted every identifier spelling it,
would report this module. It is correct code: `width` never calls Tailwind's
`raw`, and `view` never calls `width`'s parameter.

-}
width : String -> String
width raw =
    raw ++ "-full"


{-| `Tw.classes` here contains no escape hatch, only the generated API.
-}
view : Html msg
view =
    Html.div [ Tw.classes [ Tw.max_w_md, Tw.flex ] ] [ Html.text (width "w") ]
