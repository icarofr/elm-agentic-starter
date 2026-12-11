module ContractTest exposing (suite)

{-|

@docs suite

-}

import Catalog
import Domain.Money as Money
import Domain.Order as Order
import Expect
import Json.Decode as Decode
import Json.Encode as Encode
import Test exposing (Test, describe, test)


suite : Test
suite =
    describe "Wire contract"
        [ test "the API's order list decodes with the client's decoder" <|
            \_ ->
                Order.encodeList Catalog.all
                    |> Encode.encode 0
                    |> Decode.decodeString (Decode.list Order.decoder)
                    |> Result.map (List.map .id)
                    |> Expect.equal (Ok [ 1, 2, 3 ])
        , test "totals survive the round trip as integer cents, not dollars" <|
            \_ ->
                Order.encodeList Catalog.all
                    |> Encode.encode 0
                    |> Decode.decodeString (Decode.list Order.decoder)
                    |> Result.map (List.map (.total >> Money.format))
                    |> Expect.equal (Ok [ "10.50", "24.00", "0.05" ])
        , test "a malformed payload is a decode failure, not a silent default" <|
            \_ ->
                Encode.encode 0
                    (Encode.list Encode.int [ 1, 2 ])
                    |> Decode.decodeString (Decode.list Order.decoder)
                    |> Result.toMaybe
                    |> Expect.equal Nothing
        , test "an order with a float total is rejected" <|
            \_ ->
                """[{"id":1,"total":10.5}]"""
                    |> Decode.decodeString (Decode.list Order.decoder)
                    |> Result.toMaybe
                    |> Expect.equal Nothing
        ]
