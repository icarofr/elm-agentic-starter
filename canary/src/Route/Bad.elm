module Route.Bad exposing (Model, Msg(..), init, update, view)

import Html exposing (Html)


type Msg
    = ClickedRouteThing
    | SucceededRouteThing


type Model
    = RouteModel { open : Bool }


init : Model
init =
    RouteModel { open = False }


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        ClickedRouteThing ->
            ( model, Cmd.none )

        SucceededRouteThing ->
            ( model, Cmd.none )


view : Model -> Html Msg
view _ =
    Html.text "route"
