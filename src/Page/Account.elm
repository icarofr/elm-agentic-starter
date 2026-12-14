module Page.Account exposing (update, view)

{-|

@docs update, view

-}

import Design.Tokens as Tokens
import Domain.Email as Email
import Html exposing (Html)
import Model exposing (AccountModel, Model, Msg(..))
import Requests


withAccount : Model -> (AccountModel -> AccountModel) -> Model
withAccount model change =
    { model | account = change model.account }


update : Msg -> Model -> ( Model, Cmd Msg )
update msg model =
    case msg of
        UpdatedEmailDraft value ->
            ( withAccount model (\account -> { account | draft = value, error = Nothing })
            , Cmd.none
            )

        ClickedSaveAccount ->
            case Email.fromString model.account.draft of
                Ok email ->
                    ( model, Requests.saveAccount email )

                Err reason ->
                    ( withAccount model (\account -> { account | error = Just reason })
                    , Cmd.none
                    )

        SucceededSaveAccount email ->
            ( withAccount model
                (\account -> { account | email = Just email, draft = "", error = Nothing })
            , Cmd.none
            )

        FailedSaveAccount reason ->
            ( withAccount model (\account -> { account | error = Just reason })
            , Cmd.none
            )

        ClickedSignOut ->
            ( withAccount model (\account -> { account | email = Nothing }), Cmd.none )

        _ ->
            ( model, Cmd.none )


view : Model -> Html Msg
view model =
    case model.account.email of
        Nothing ->
            signInForm model.account.draft model.account.error

        Just email ->
            Tokens.row
                [ Tokens.p (Email.toString email)
                , Tokens.button ClickedSignOut "Sign out"
                ]


signInForm : String -> Maybe String -> Html Msg
signInForm draft error =
    Tokens.stack Tokens.SpaceS4
        [ Tokens.textInput
            { onChange = UpdatedEmailDraft
            , text = draft
            , label = "Email"
            }
        , Tokens.cluster Tokens.AlignCenter
            [ Tokens.button ClickedSaveAccount "Save"
            ]
        , case error of
            Nothing ->
                Html.text ""

            Just reason ->
                Tokens.p reason
        ]
