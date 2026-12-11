module Requests exposing (loadOrders, saveAccount)

{-|

@docs loadOrders, saveAccount

-}

import Domain.Email as Email exposing (Email)
import Domain.Order
import Http
import Json.Decode as Decode
import Json.Encode as Encode
import Model exposing (Msg(..))


loadOrders : Cmd Msg
loadOrders =
    Http.get
        { url = "/api/orders"
        , expect =
            Http.expectJson
                (toMsg SucceededLoadOrders FailedLoadOrders)
                (Decode.list Domain.Order.decoder)
        }


saveAccount : Email -> Cmd Msg
saveAccount email =
    Http.post
        { url = "/api/account"
        , body =
            Http.jsonBody
                (Encode.object [ ( "email", Encode.string (Email.toString email) ) ])
        , expect = Http.expectJson (toMsg SucceededSaveAccount FailedSaveAccount) emailDecoder
        }


toMsg : (a -> msg) -> (String -> msg) -> Result Http.Error a -> msg
toMsg onSuccess onFailure response =
    case response of
        Ok value ->
            onSuccess value

        Err error ->
            onFailure (describe error)


describe : Http.Error -> String
describe error =
    case error of
        Http.BadUrl url ->
            "Malformed URL: " ++ url

        Http.Timeout ->
            "The request timed out."

        Http.NetworkError ->
            "Network unreachable."

        Http.BadStatus status ->
            "Server returned " ++ String.fromInt status ++ "."

        Http.BadBody detail ->
            "Could not decode the response: " ++ detail


emailDecoder : Decode.Decoder Email
emailDecoder =
    Decode.string
        |> Decode.andThen
            (\raw ->
                case Email.fromString raw of
                    Ok email ->
                        Decode.succeed email

                    Err reason ->
                        Decode.fail reason
            )
