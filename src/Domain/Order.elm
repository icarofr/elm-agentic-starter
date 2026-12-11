module Domain.Order exposing (Order, decoder, encodeList)

{-|

@docs Order, decoder, encodeList

-}

import Domain.Money as Money exposing (Money)
import Json.Decode as Decode exposing (Decoder)
import Json.Encode as Encode


type alias Order =
    { id : Int
    , total : Money
    }


decoder : Decoder Order
decoder =
    Decode.map2 Order
        (Decode.field "id" Decode.int)
        (Decode.field "total" (Decode.map Money.fromCents Decode.int))


encode : Order -> Encode.Value
encode order =
    Encode.object
        [ ( "id", Encode.int order.id )
        , ( "total", Encode.int (Money.cents order.total) )
        ]


encodeList : List Order -> Encode.Value
encodeList =
    Encode.list encode
