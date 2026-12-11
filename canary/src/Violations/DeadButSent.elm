module Violations.DeadButSent exposing (Msg(..))

{-|

@docs Msg

-}


type Msg
    = ClickedGhost


discard : a -> Maybe a
discard _ =
    Nothing


ghost : Maybe Msg
ghost =
    discard ClickedGhost
