module Effect exposing
    ( Effect, batch, fromCmd, map, none
    , perform
    )

{-|

@docs Effect, batch, fromCmd, map, none

-}


type Effect msg
    = Effect (Cmd msg)


none : Effect msg
none =
    Effect Cmd.none


fromCmd : Cmd msg -> Effect msg
fromCmd =
    Effect


batch : List (Effect msg) -> Effect msg
batch effects =
    Effect (Cmd.batch (List.map (\(Effect cmd) -> cmd) effects))


map : (a -> b) -> Effect a -> Effect b
map fn (Effect cmd) =
    Effect (Cmd.map fn cmd)


perform :
    { helpers
        | fromPageMsg : userMsg -> mappedMsg
    }
    -> Effect userMsg
    -> Cmd mappedMsg
perform helpers (Effect cmd) =
    Cmd.map helpers.fromPageMsg cmd
