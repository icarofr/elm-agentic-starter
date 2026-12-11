module NeverTest exposing (suite)

{-|

@docs suite

-}

import Expect
import Shared
import Test exposing (Test, describe, test)


eliminate : Shared.Msg -> String
eliminate =
    never


neverReceives : List Shared.Msg -> List String
neverReceives messages =
    List.map eliminate messages


suite : Test
suite =
    describe "Shared.Msg is uninhabited (a guarantee the compiler enforces)"
        [ test "List.map over an uninhabited type is total, and the list is empty" <|
            \_ ->
                neverReceives []
                    |> Expect.equal []
        ]
