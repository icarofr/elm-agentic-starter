module Domain.Money exposing (Money, add, cents, fromCents, format)

{-|

@docs Money, add, cents, fromCents, format

-}


type Money
    = Money Int


fromCents : Int -> Money
fromCents =
    Money


cents : Money -> Int
cents (Money value) =
    value


add : Money -> Money -> Money
add (Money a) (Money b) =
    Money (a + b)


format : Money -> String
format (Money value) =
    let
        sign =
            if value < 0 then
                "-"

            else
                ""

        absolute =
            abs value

        whole =
            absolute // 100

        fraction =
            absolute - (whole * 100)

        padded =
            String.padLeft 2 '0' (String.fromInt fraction)
    in
    sign ++ String.fromInt whole ++ "." ++ padded
