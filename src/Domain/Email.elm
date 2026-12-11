module Domain.Email exposing (Email, toString, fromString)

{-|

@docs Email, toString, fromString

-}


type Email
    = Email String


fromString : String -> Result String Email
fromString raw =
    let
        candidate =
            String.trim raw

        parts =
            String.split "@" candidate

        valid =
            case parts of
                [ local, domain ] ->
                    not (String.isEmpty local)
                        && String.contains "." domain
                        && not (String.endsWith "." domain)

                _ ->
                    False
    in
    if valid then
        Ok (Email candidate)

    else
        Err ("`" ++ raw ++ "` is not an email address")


toString : Email -> String
toString (Email value) =
    value
