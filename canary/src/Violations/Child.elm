module Violations.Child exposing (Model, Msg(..), init, update)

import Html exposing (Html)


type alias Model =
    { open : Bool }


type Msg
    = ClickedToggle


init : Model
init =
    { open = False }


update : Msg -> Model -> ( Model, Cmd Msg )
update _ model =
    ( model, Cmd.none )


view : Model -> Html Msg
view _ =
    Html.text ""
