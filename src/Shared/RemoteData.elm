module Shared.RemoteData exposing (RemoteData(..), fromResult, map)

{-|

@docs RemoteData, fromResult, map

-}


type RemoteData error value
    = NotAsked
    | Loading
    | Failure error
    | Success value


fromResult : Result error value -> RemoteData error value
fromResult result =
    case result of
        Ok value ->
            Success value

        Err error ->
            Failure error


map : (a -> b) -> RemoteData error a -> RemoteData error b
map fn data =
    case data of
        NotAsked ->
            NotAsked

        Loading ->
            Loading

        Failure error ->
            Failure error

        Success value ->
            Success (fn value)
