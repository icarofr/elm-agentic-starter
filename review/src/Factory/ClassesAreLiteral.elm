module Factory.ClassesAreLiteral exposing (rule)

{-|

@docs rule

-}

import Elm.Syntax.Expression as Expression exposing (Expression)
import Elm.Syntax.Node as Node exposing (Node)
import Elm.Syntax.Range exposing (Range)
import Review.ModuleNameLookupTable as ModuleNameLookupTable exposing (ModuleNameLookupTable)
import Review.Rule as Rule exposing (Error, Rule)
import Set exposing (Set)


rule : Rule
rule =
    Rule.newProjectRuleSchema "Factory.ClassesAreLiteral" ()
        |> Rule.withModuleVisitor moduleVisitor
        |> Rule.withModuleContextUsingContextCreator
            { fromProjectToModule = fromProjectToModule
            , fromModuleToProject = fromModuleToProject
            , foldProjectContexts = foldProjectContexts
            }
        |> Rule.fromProjectRuleSchema


tailwindModule : String
tailwindModule =
    "Tailwind"


type alias Context =
    { lookupTable : ModuleNameLookupTable }


type alias ProjectContext =
    ()


moduleVisitor :
    Rule.ModuleRuleSchema {} Context
    -> Rule.ModuleRuleSchema { hasAtLeastOneVisitor : () } Context
moduleVisitor schema =
    schema
        |> Rule.withExpressionEnterVisitor expressionVisitor


fromProjectToModule : Rule.ContextCreator ProjectContext Context
fromProjectToModule =
    Rule.initContextCreator
        (\lookupTable _ -> { lookupTable = lookupTable })
        |> Rule.withModuleNameLookupTable


fromModuleToProject : Rule.ContextCreator Context ProjectContext
fromModuleToProject =
    Rule.initContextCreator (\_ -> ())


foldProjectContexts : ProjectContext -> ProjectContext -> ProjectContext
foldProjectContexts _ _ =
    ()


expressionVisitor : Node Expression -> Context -> ( List (Error {}), Context )
expressionVisitor node context =
    case Node.value node of
        Expression.Application (head :: args) ->
            if isClassesCall context head then
                case args of
                    [ argument ] ->
                        case Node.value argument of
                            Expression.ListExpr elements ->
                                case firstRejectedElement context elements of
                                    Just bad ->
                                        ( [ error (Node.range bad) ], context )

                                    Nothing ->
                                        ( [], context )

                            _ ->
                                ( [ error (Node.range argument) ], context )

                    _ ->
                        ( [], context )

            else
                ( [], context )

        _ ->
            ( [], context )


generatedModules : Set String
generatedModules =
    Set.fromList
        [ tailwindModule
        , String.join "." [ tailwindModule, "Theme" ]
        , String.join "." [ tailwindModule, "Breakpoints" ]
        ]


isGenerated : Context -> Node Expression -> Bool
isGenerated context node =
    case Node.value node of
        Expression.FunctionOrValue _ _ ->
            case ModuleNameLookupTable.moduleNameFor context.lookupTable node of
                Just name ->
                    Set.member (String.join "." name) generatedModules

                Nothing ->
                    False

        _ ->
            False


isClassesCall : Context -> Node Expression -> Bool
isClassesCall context head =
    case Node.value head of
        Expression.FunctionOrValue _ name ->
            name == "classes" && isGenerated context head

        _ ->
            False


firstRejectedElement : Context -> List (Node Expression) -> Maybe (Node Expression)
firstRejectedElement context elements =
    case List.filter (\element -> not (extracts context element)) elements of
        bad :: _ ->
            Just bad

        [] ->
            Nothing


extracts : Context -> Node Expression -> Bool
extracts context element =
    case Node.value element of
        Expression.FunctionOrValue _ _ ->
            isGenerated context element

        Expression.Application (head :: args) ->
            isGenerated context head && List.all (extracts context) args

        Expression.ListExpr elements ->
            List.all (extracts context) elements

        Expression.Literal _ ->
            True

        Expression.IfBlock _ thenBranch elseBranch ->
            extracts context thenBranch && extracts context elseBranch

        Expression.CaseExpression { cases } ->
            List.all (\( _, branch ) -> extracts context branch) cases

        Expression.ParenthesizedExpression inner ->
            extracts context inner

        _ ->
            False


error : Range -> Error {}
error range =
    Rule.error
        { message = "A Tailwind class is not written literally, so no CSS rule is generated for it."
        , details =
            [ "`elm-tailwind-classes` extracts classes by walking this file's syntax. It sees a"
            , "list literal, a literal `if`/`case` branch, and a `Tw.raw` string. It does NOT see a"
            , "variable, a `List.map`, a top-level constant, or a helper that returns `Tailwind`."
            , ""
            , "The build still succeeds and the class still appears in the DOM — it simply has no"
            , "rule behind it, so the element renders unstyled. Gate check 11b would catch it in"
            , "the built output, but only after a full build."
            , ""
            , "Fix: write the class inline. If the value must vary, branch on a literal with"
            , "`if`/`case` so every branch is a class the extractor can read, or add a named"
            , "token to `Design/Tokens` and use it here."
            ]
        }
        range
