module Route.Good exposing (Model, Msg, init, update, view)

{-|

@docs Model, Msg, init, update, view

-}

import Html exposing (Html)


type alias Model =
    { open : Bool }


type alias Msg =
    ()


init : Model
init =
    { open = False }


update : Msg -> Model -> ( Model, Cmd Msg )
update _ model =
    ( model, Cmd.none )


view : Model -> Html Msg
view _ =
    Html.text "route"
