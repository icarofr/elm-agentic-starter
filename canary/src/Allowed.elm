module Allowed exposing (Model, Msg(..), Template, init, renderRow, template, update, viewHeader, viewPage)

import Html exposing (Html)
import Html.Events


type alias Model =
    { count : Int
    , phase : Phase
    , search : String
    }


type Phase
    = Idle
    | Saving


type Msg
    = ClickedIncrement
    | ToggledExpanded Bool
    | UpdatedSearch { value : String }
    | Advanced Phase
    | SucceededSaveOrder
    | FailedSaveOrder String


init : Model
init =
    { count = 0
    , phase = Idle
    , search = ""
    }


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        ClickedIncrement ->
            ( { model | count = model.count + 1 }, Cmd.none )

        ToggledExpanded _ ->
            ( model, Cmd.none )

        UpdatedSearch { value } ->
            ( { model | search = value }, Cmd.none )

        Advanced phase ->
            ( { model | phase = phase }, Cmd.none )

        SucceededSaveOrder ->
            ( { model | phase = Idle }, Cmd.none )

        FailedSaveOrder _ ->
            ( { model | phase = Idle }, Cmd.none )


viewPage : Model -> { title : String, body : List (Html Msg) }
viewPage model =
    { title = "Allowed"
    , body =
        [ viewHeader model
        , Html.text (String.fromInt model.count)
        , Html.button [ Html.Events.onClick ClickedIncrement ] [ Html.text "+" ]
        , Html.button [ Html.Events.onClick (ToggledExpanded True) ] [ Html.text "toggle" ]
        , Html.input [ Html.Events.onInput (\v -> UpdatedSearch { value = v }) ] []
        , Html.button [ Html.Events.onClick (Advanced Idle) ] [ Html.text "advance" ]
        , Html.button
            [ Html.Events.onClick
                (if model.count > 10 then
                    FailedSaveOrder "too many"

                 else
                    SucceededSaveOrder
                )
            ]
            [ Html.text "save" ]
        ]
    }


viewHeader : Model -> Html Msg
viewHeader model =
    Html.h1 [] [ Html.text model.search ]


renderRow : Int -> Html msg
renderRow n =
    Html.li [] [ Html.text (String.fromInt n) ]


type alias Template msg model =
    { init : model
    , update : msg -> model -> ( model, Cmd msg )
    , view : model -> Html msg
    , subscriptions : model -> Sub msg
    }


template : Template Msg Model
template =
    { init = init
    , update = update
    , view = viewPage >> .body >> List.head >> Maybe.withDefault (Html.text "")
    , subscriptions = \_ -> Sub.none
    }
