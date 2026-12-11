module AllowKid exposing (Action(..), Model, update, view)

import Html exposing (Html)


type alias Model =
    { open : Bool }


type Action
    = ClickedToggle


view : Html Action
view =
    Html.text "kid"


update : Action -> Model -> ( Model, Cmd Action )
update _ model =
    ( model, Cmd.none )
