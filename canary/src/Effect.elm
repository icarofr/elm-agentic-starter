module Effect exposing (Effect, batch, fromCmd, map, none)

import Platform.Cmd as Cmd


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
