module Domain.Sealed exposing (Sealed, fromRaw, toRaw)

{-|

@docs Sealed, fromRaw, toRaw

-}


type Sealed
    = Sealed String


fromRaw : String -> Sealed
fromRaw raw =
    Sealed raw


toRaw : Sealed -> String
toRaw (Sealed raw) =
    raw
