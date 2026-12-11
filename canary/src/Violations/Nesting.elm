module Violations.Nesting exposing (Model, Msg(..), init, update)

import Violations.Child


type alias Model =
    { n : Int }


type Msg
    = ChildClicked Violations.Child.Msg
    | ClickedIncrement


init : Model
init =
    { n = 0 }


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        ChildClicked _ ->
            ( model, Cmd.none )

        ClickedIncrement ->
            ( { model | n = model.n + 1 }, Cmd.none )
