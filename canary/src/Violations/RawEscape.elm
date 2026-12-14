module Violations.RawEscape exposing (aliased, smuggled, unqualified)

{-| The three spellings of one repeated literal.

the old `check-raw-literals` matcher matched the text `Tw.raw "…"`. Only `smuggled`
below is that spelling; `unqualified` reaches the same function through
`import … exposing (raw)` and `aliased` through a second module alias. A regular
expression sees neither, so before `Factory.NoRawLiteralEscape` existed all three
compiled, all three generated the same class, and the repetition check reported
that no raw literal was used at all.

This module is also a location violation: `raw` belongs in `Design.Tokens`, and a
page-level call is the failure the location half exists for.

@docs aliased, smuggled, unqualified

-}

import Html exposing (Html)
import Tailwind as Tw exposing (Tailwind, raw)


{-| The spelling the old regex was written for.
-}
smuggled : Tailwind
smuggled =
    Tw.raw "max-w-2xl"


{-| `raw` reached through `exposing`, so no `Tw.` appears at the call site.
-}
unqualified : Tailwind
unqualified =
    raw "max-w-2xl"


{-| A second module alias. No text matcher can know `T` is `Tailwind`.
-}
aliased : Tailwind
aliased =
    T.raw "max-w-2xl"


{-| Not part of the violation; keeps the module non-empty for the compiler.
-}
view : Html msg
view =
    Html.div [ Tw.classes [ smuggled, unqualified, aliased ] ] []
