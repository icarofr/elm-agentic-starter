module Violations.Dead exposing (Model, Msg(..), init, update, view)

import Html exposing (Html)


type Msg
    = ClickedReload
    | NeverProduced


type alias Model =
    { loaded : Bool }


init : Model
init =
    { loaded = False }


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        ClickedReload ->
            ( { model | loaded = True }, Cmd.none )

        NeverProduced ->
            ( model, Cmd.none )


view : Model -> Html Msg
view _ =
    Html.text "only ClickedReload is ever produced"
