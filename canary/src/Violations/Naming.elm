module Violations.Naming exposing (Msg(..))


type Msg
    = SetModalOpen Bool
    | UpdateSearchQuery String
    | GotPlayers (List String)
    | Noop
