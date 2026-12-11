module Factory.NoDeadMessage exposing (rule)

{-|

@docs rule

-}

import Elm.Syntax.Declaration as Declaration exposing (Declaration)
import Elm.Syntax.Expression as Expression exposing (Expression)
import Elm.Syntax.Node as Node exposing (Node)
import Elm.Syntax.Range exposing (Range)
import Review.Rule as Rule exposing (Error, Rule)
import Set exposing (Set)


type alias Context =
    { constructors : List (Node String)
    , sent : Set String
    , selfKey : Rule.ModuleKey
    , inArgument : List Range
    , inList : List Range
    }


type alias ProjectContext =
    { constructors : List ( Rule.ModuleKey, Node String )
    , sent : Set String
    }


rule : Rule
rule =
    Rule.newProjectRuleSchema "Factory.NoDeadMessage"
        { constructors = [], sent = Set.empty }
        |> Rule.withModuleVisitor moduleVisitor
        |> Rule.withModuleContextUsingContextCreator
            { fromProjectToModule = fromProjectToModule
            , fromModuleToProject = fromModuleToProject
            , foldProjectContexts = foldProjectContexts
            }
        |> Rule.withFinalProjectEvaluation finalEvaluation
        |> Rule.fromProjectRuleSchema


moduleVisitor :
    Rule.ModuleRuleSchema {} Context
    -> Rule.ModuleRuleSchema { hasAtLeastOneVisitor : () } Context
moduleVisitor schema =
    schema
        |> Rule.withDeclarationEnterVisitor declarationVisitor
        |> Rule.withExpressionEnterVisitor expressionVisitor


fromProjectToModule : Rule.ContextCreator ProjectContext Context
fromProjectToModule =
    Rule.initContextCreator
        (\moduleKey _ ->
            { constructors = []
            , sent = Set.empty
            , selfKey = moduleKey
            , inArgument = []
            , inList = []
            }
        )
        |> Rule.withModuleKey


fromModuleToProject : Rule.ContextCreator Context ProjectContext
fromModuleToProject =
    Rule.initContextCreator
        (\context ->
            { constructors = List.map (\node -> ( context.selfKey, node )) context.constructors
            , sent = context.sent
            }
        )


foldProjectContexts : ProjectContext -> ProjectContext -> ProjectContext
foldProjectContexts left right =
    { constructors = left.constructors ++ right.constructors
    , sent = Set.union left.sent right.sent
    }


declarationVisitor : Node Declaration -> Context -> ( List (Error {}), Context )
declarationVisitor node context =
    case Node.value node of
        Declaration.CustomTypeDeclaration custom ->
            if Node.value custom.name == "Msg" then
                ( []
                , { context | constructors = List.map (.name << Node.value) custom.constructors }
                )

            else
                ( [], context )

        _ ->
            ( [], context )


expressionVisitor : Node Expression -> Context -> ( List (Error {}), Context )
expressionVisitor node context =
    case Node.value node of
        Expression.Application (head :: args) ->
            ( []
            , { context
                | sent = Set.union (namesIn head) context.sent
                , inArgument = List.map Node.range args ++ context.inArgument
              }
            )

        Expression.ListExpr items ->
            ( [], { context | inList = List.map Node.range items ++ context.inList } )

        Expression.OperatorApplication _ _ left right ->
            ( []
            , { context | sent = Set.union (namesIn left) (Set.union (namesIn right) context.sent) }
            )

        Expression.ParenthesizedExpression inner ->
            ( [], { context | sent = Set.union (namesIn inner) context.sent } )

        Expression.FunctionOrValue _ name ->
            let
                here =
                    Node.range node
            in
            if List.member here context.inArgument then
                ( [], { context | sent = Set.insert name context.sent } )

            else if List.member here context.inList then
                ( [], context )

            else
                ( [], { context | sent = Set.insert name context.sent } )

        _ ->
            ( [], context )


namesIn : Node Expression -> Set String
namesIn node =
    case Node.value node of
        Expression.FunctionOrValue _ name ->
            Set.singleton name

        Expression.Application (head :: _) ->
            namesIn head

        _ ->
            Set.empty


finalEvaluation : ProjectContext -> List (Error { useErrorForModule : () })
finalEvaluation project =
    project.constructors
        |> List.filter (\( _, nameNode ) -> not (Set.member (Node.value nameNode) project.sent))
        |> List.map
            (\( key, nameNode ) ->
                Rule.errorForModule key
                    { message = "`" ++ Node.value nameNode ++ "` is never produced."
                    , details =
                        [ "Nothing in the project constructs this message, so no view can send it"
                        , "and no update branch can ever run. `NoUnused` does not report this: a"
                        , "constructor mentioned in a `case` counts as used even when nothing sends it."
                        , "Either have a view produce it, or delete it. A message that cannot happen"
                        , "is a branch every future reader must reason about and cannot test."
                        ]
                    }
                    (Node.range nameNode)
            )
