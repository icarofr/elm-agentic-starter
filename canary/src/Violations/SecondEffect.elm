module Violations.SecondEffect exposing (Msg(..), update)

import Effect exposing (Effect)


type Msg
    = ClickedRefresh
    | SucceededRefresh


type alias Model =
    { count : Int }


update : Msg -> Model -> ( Model, Effect Msg )
update msg model =
    case msg of
        ClickedRefresh ->
            ( model, Effect.none )

        SucceededRefresh ->
            ( { model | count = model.count + 1 }, Effect.fromCmd Cmd.none )
