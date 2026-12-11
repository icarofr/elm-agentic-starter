module DomainTest exposing (suite)

{-|

@docs suite

-}

import Domain.Email as Email
import Domain.Money as Money
import Expect
import Fuzz exposing (Fuzzer)
import Shared.RemoteData as RemoteData
import Test exposing (Test, describe, fuzz, test)


suite : Test
suite =
    describe "Domain"
        [ describe "Email"
            [ test "rejects an address with no domain dot" <|
                \_ ->
                    Email.fromString "a@b"
                        |> Expect.equal (Err "`a@b` is not an email address")
            , test "accepts a well-formed address" <|
                \_ ->
                    Email.fromString "dev@example.com"
                        |> Result.map Email.toString
                        |> Expect.equal (Ok "dev@example.com")
            , test "trims surrounding whitespace" <|
                \_ ->
                    Email.fromString "  dev@example.com  "
                        |> Result.map Email.toString
                        |> Expect.equal (Ok "dev@example.com")
            , test "rejects a trailing-dot domain" <|
                \_ ->
                    Email.fromString "a@b."
                        |> Result.toMaybe
                        |> Expect.equal Nothing
            , fuzz Fuzz.string "never produces an Ok for a string with no @" <|
                \raw ->
                    if String.contains "@" raw then
                        Expect.pass

                    else
                        Email.fromString raw
                            |> Result.toMaybe
                            |> Expect.equal Nothing
            ]
        , describe "Money"
            [ test "formats cents with two digits" <|
                \_ ->
                    Money.fromCents 5 |> Money.format |> Expect.equal "0.05"
            , test "formats a negative amount with a leading sign" <|
                \_ ->
                    Money.fromCents -1250 |> Money.format |> Expect.equal "-12.50"
            , fuzz (Fuzz.intRange 0 1000000) "addition is associative over cents" <|
                \cents ->
                    let
                        a =
                            Money.fromCents cents

                        b =
                            Money.fromCents (cents // 3)

                        c =
                            Money.fromCents (cents // 7)
                    in
                    Money.add (Money.add a b) c
                        |> Money.cents
                        |> Expect.equal (Money.cents (Money.add a (Money.add b c)))
            ]
        , describe "RemoteData"
            [ test "fromResult maps Ok to Success" <|
                \_ ->
                    RemoteData.fromResult (Ok 1)
                        |> Expect.equal (RemoteData.Success 1)
            , test "fromResult maps Err to Failure" <|
                \_ ->
                    RemoteData.fromResult (Err "boom")
                        |> Expect.equal (RemoteData.Failure "boom")
            , fuzz fuzzer "map preserves the failure case" <|
                \( data, fn ) ->
                    case data of
                        RemoteData.Failure _ ->
                            RemoteData.map fn data
                                |> Expect.equal data

                        _ ->
                            Expect.pass
            ]
        ]


fuzzer : Fuzzer ( RemoteData.RemoteData String Int, Int -> Int )
fuzzer =
    Fuzz.oneOf
        [ Fuzz.constant ( RemoteData.NotAsked, identity )
        , Fuzz.constant ( RemoteData.Loading, identity )
        , Fuzz.constant ( RemoteData.Failure "e", identity )
        , Fuzz.map (\n -> ( RemoteData.Success n, \x -> x + 1 )) Fuzz.int
        ]
