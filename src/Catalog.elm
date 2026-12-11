module Catalog exposing (all, byId)

{-|

@docs all, byId

-}

import Domain.Money as Money
import Domain.Order exposing (Order)


all : List Order
all =
    [ { id = 1, total = Money.fromCents 1050 }
    , { id = 2, total = Money.fromCents 2400 }
    , { id = 3, total = Money.fromCents 5 }
    ]


byId : String -> Maybe Order
byId raw =
    raw
        |> String.toInt
        |> Maybe.andThen
            (\id -> List.filter (\order -> order.id == id) all |> List.head)
