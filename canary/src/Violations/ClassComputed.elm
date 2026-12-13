module Violations.ClassComputed exposing (view)

import Html exposing (Html, text)
import Tailwind as Tw exposing (classes)
import Tailwind.Theme as Theme


{-| A canary for the silent-extraction hazard.

Every class below is written in a form `elm-tailwind-classes` cannot see, so none
of them would generate a CSS rule. All of it compiles, and the markup would
carry the class names.

This file exists so `Factory.ClassesAreLiteral` has something to fail on. If the
rule is deleted this file stops reporting, and check 3 says so, which is the
difference between a rule that exists and a rule that works.

The three shapes are the ones measured to fail (see the rule's module doc): a
`List.map`, a function parameter, and a top-level constant. Each is annotated
with a line comment rather than a doc comment, because this module already has
its module doc and Elm nests comment delimiters: writing the opening delimiter
inside this block would open a second, unclosed comment.

-}



-- Shape 1: a `List.map`. The extractor sees an application, not a literal.


mapped : List Theme.Spacing -> Html msg
mapped spacings =
    Html.div [ classes (List.map Tw.p spacings) ] [ text "mapped" ]



-- Shape 2: a parameter. The extractor sees a name it cannot resolve.


parameterised : Theme.Spacing -> Html msg
parameterised spacing =
    Html.div [ classes [ Tw.gap spacing ] ] [ text "parameter" ]



-- Shape 3: a top-level constant of type `Tailwind`.


padToken : Tw.Tailwind
padToken =
    Tw.p Theme.s4


fromConstant : Html msg
fromConstant =
    Html.div [ classes [ padToken ] ] [ text "constant" ]


view : Html msg
view =
    Html.div []
        [ mapped [ Theme.s2 ]
        , parameterised Theme.s4
        , fromConstant
        ]
