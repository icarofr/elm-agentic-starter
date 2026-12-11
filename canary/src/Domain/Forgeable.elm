module Domain.Forgeable exposing (Forged(..), fromRaw)


type Forged
    = Forged String


fromRaw : String -> Forged
fromRaw raw =
    Forged raw
