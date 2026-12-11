module Factory.MessageNaming exposing (rule)

{-|

@docs rule

-}

import Elm.Syntax.Declaration as Declaration exposing (Declaration)
import Elm.Syntax.Node as Node exposing (Node)
import Elm.Syntax.Type as Type
import Review.Rule as Rule exposing (Error, Rule)


rule : Rule
rule =
    Rule.newModuleRuleSchema "Factory.MessageNaming" ()
        |> Rule.withDeclarationEnterVisitor declarationVisitor
        |> Rule.fromModuleRuleSchema


declarationVisitor : Node Declaration -> () -> ( List (Error {}), () )
declarationVisitor node context =
    case Node.value node of
        Declaration.CustomTypeDeclaration custom ->
            if Node.value custom.name == "Msg" then
                ( List.concatMap checkConstructor custom.constructors, context )

            else
                ( [], context )

        _ ->
            ( [], context )


checkConstructor : Node Type.ValueConstructor -> List (Error {})
checkConstructor constructor =
    let
        nameNode =
            (Node.value constructor).name

        name =
            Node.value nameNode
    in
    if List.member name noOpNames then
        [ Rule.error
            { message = "`" ++ name ++ "` is a no-op message."
            , details =
                [ "A message names something that happened. A constructor that exists only so a"
                , "result has something to send is noise in the log and a place for logic to hide."
                , "If a command has nothing to report, make it silent instead of inventing a message."
                ]
            }
            (Node.range nameNode)
        ]

    else if String.startsWith "Got" name then
        [ Rule.error
            { message = "`" ++ name ++ "` uses the `Got*` prefix."
            , details =
                [ "`Got*` is the signature of a parent wrapping a child's message. Name the fact"
                , "instead: what happened, to what. `SucceededLoadPlayers`, `FailedSaveOrder`."
                , "A parent's message for a child's event names the child: `ToggledNotify`."
                ]
            }
            (Node.range nameNode)
        ]

    else if startsWithInstruction name then
        [ Rule.error
            { message = "`" ++ name ++ "` is an instruction, not a fact."
            , details =
                [ "`Set*` and `Update*` move the decision into the view. A message should report"
                , "what the user did (`ClickedDiscard`) or what the system observed"
                , "(`SucceededSaveNote`), and `update` decides what it means."
                ]
            }
            (Node.range nameNode)
        ]

    else
        []


startsWithInstruction : String -> Bool
startsWithInstruction name =
    List.any (\prefix -> isPrefixOfWord prefix name) [ "Set", "Update", "Save", "Load" ]


isPrefixOfWord : String -> String -> Bool
isPrefixOfWord prefix name =
    case String.split "" name of
        _ ->
            if not (String.startsWith prefix name) then
                False

            else
                let
                    rest =
                        String.dropLeft (String.length prefix) name
                in
                case String.uncons rest of
                    Nothing ->
                        False

                    Just ( first, _ ) ->
                        Char.isUpper first


noOpNames : List String
noOpNames =
    [ "Noop", "NoOp", "Nop", "None" ]
