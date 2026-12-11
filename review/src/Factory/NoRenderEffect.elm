module Factory.NoRenderEffect exposing (rule)

{-|

@docs rule

-}

import Dict exposing (Dict)
import Elm.Syntax.Declaration as Declaration exposing (Declaration)
import Elm.Syntax.Expression as Expression exposing (Expression)
import Elm.Syntax.File exposing (File)
import Elm.Syntax.Node as Node exposing (Node(..))
import Elm.Syntax.TypeAnnotation as TypeAnnotation exposing (TypeAnnotation)
import Factory.Types as Types
import Review.ModuleNameLookupTable as ModuleNameLookupTable exposing (ModuleNameLookupTable)
import Review.Rule as Rule exposing (Error, Rule)
import Set exposing (Set)


forbiddenModules : List String
forbiddenModules =
    [ "Http"
    , "Graphql.Http"
    , "Graphql.Operation"
    , "Api.Query"
    , "Api.Mutation"
    , "BackendTask.Http"
    , "Pages.Fetcher"
    , "Browser.Navigation"
    , "Process"
    , "Task"
    , "Time"
    ]


type alias Context =
    { moduleName : String
    , lookupTable : ModuleNameLookupTable
    , renderedAliases : Set String
    , inRendering : Bool
    , currentFunction : Maybe String
    , calls : Dict String (Set String)
    , pending : Dict String (List ( String, Node Expression ))
    , effectful : Set String
    , appliedHeads : Set ( Int, Int )
    }


rule : Rule
rule =
    Rule.newProjectRuleSchema "Factory.NoRenderEffect" initialProjectContext
        |> Rule.withModuleVisitor moduleVisitor
        |> Rule.withContextFromImportedModules
        |> Rule.withModuleContextUsingContextCreator
            { fromProjectToModule = fromProjectToModule
            , fromModuleToProject = fromModuleToProject
            , foldProjectContexts = foldProjectContexts
            }
        |> Rule.fromProjectRuleSchema


type alias ProjectContext =
    { renderedAliases : Dict String (Set String) }


initialProjectContext : ProjectContext
initialProjectContext =
    { renderedAliases = Dict.empty }


moduleVisitor :
    Rule.ModuleRuleSchema {} Context
    -> Rule.ModuleRuleSchema { hasAtLeastOneVisitor : () } Context
moduleVisitor schema =
    schema
        |> Rule.withDeclarationEnterVisitor declarationVisitor
        |> Rule.withExpressionEnterVisitor expressionVisitor
        |> Rule.withFinalModuleEvaluation finalEvaluation


fromModuleToProject : Rule.ContextCreator Context ProjectContext
fromModuleToProject =
    Rule.initContextCreator
        (\moduleName context ->
            { renderedAliases = Dict.singleton (String.join "." moduleName) context.renderedAliases }
        )
        |> Rule.withModuleName


foldProjectContexts : ProjectContext -> ProjectContext -> ProjectContext
foldProjectContexts left right =
    { renderedAliases = Dict.union left.renderedAliases right.renderedAliases }


fromProjectToModule : Rule.ContextCreator ProjectContext Context
fromProjectToModule =
    Rule.initContextCreator
        (\lookupTable ast projectContext ->
            { moduleName = ""
            , lookupTable = lookupTable
            , renderedAliases =
                Set.union
                    (Set.fromList (aliasesIn ast))
                    (projectContext.renderedAliases
                        |> Dict.values
                        |> List.foldl Set.union Set.empty
                    )
            , inRendering = False
            , currentFunction = Nothing
            , calls = Dict.empty
            , pending = Dict.empty
            , effectful = Set.empty
            , appliedHeads = Set.empty
            }
        )
        |> Rule.withModuleNameLookupTable
        |> Rule.withFullAst


aliasesIn : File -> List String
aliasesIn ast =
    ast.declarations
        |> List.filterMap
            (\declaration ->
                case Types.typeOfDeclaration declaration of
                    Just annotation ->
                        if renders Set.empty annotation then
                            case Node.value declaration of
                                Declaration.AliasDeclaration alias ->
                                    Just (Node.value alias.name)

                                _ ->
                                    Nothing

                        else
                            Nothing

                    Nothing ->
                        Nothing
            )


declarationVisitor : Node Declaration -> Context -> ( List (Error {}), Context )
declarationVisitor node context =
    case Node.value node of
        Declaration.FunctionDeclaration function ->
            let
                implementation =
                    Node.value function.declaration

                name =
                    Node.value implementation.name

                rendersThis =
                    declaresRendering context function

                effectfulThis =
                    declaresEffect function
            in
            ( []
            , if rendersThis then
                { context
                    | inRendering = True
                    , currentFunction = Just name
                    , effectful = effectfulIf effectfulThis name context.effectful
                    , renderedAliases = context.renderedAliases
                }

              else
                { context
                    | inRendering = False
                    , currentFunction = Just name
                    , effectful =
                        effectfulIf effectfulThis name context.effectful
                }
            )

        _ ->
            ( [], { context | inRendering = False, currentFunction = Nothing } )


effectfulIf : Bool -> String -> Set String -> Set String
effectfulIf condition name set =
    if condition then
        Set.insert name set

    else
        set


declaresRendering : Context -> Expression.Function -> Bool
declaresRendering context function =
    case function.signature of
        Just signature ->
            isRenderingName (currentName function)
                || renders context.renderedAliases (Node.value signature).typeAnnotation

        Nothing ->
            isRenderingName (currentName function)


currentName : Expression.Function -> String
currentName function =
    Node.value (Node.value function.declaration).name


isRenderingName : String -> Bool
isRenderingName name =
    String.startsWith "view" name || String.startsWith "render" name


renders : Set String -> Node TypeAnnotation -> Bool
renders aliases annotation =
    let
        names =
            Set.union aliases Types.foreignRenderTypeNames
    in
    renderedValue names annotation


renderedValue : Set String -> Node TypeAnnotation -> Bool
renderedValue names annotation =
    case Node.value annotation of
        TypeAnnotation.Typed (Node _ ( _, typeName )) args ->
            Set.member typeName names || List.any (renderedValue names) args

        TypeAnnotation.Tupled members ->
            List.any (renderedValue names) members

        TypeAnnotation.Record fields ->
            List.any (renderedValue names) (nonFunctionFields fields)

        TypeAnnotation.GenericRecord _ fields ->
            List.any (renderedValue names) (nonFunctionFields (Node.value fields))

        TypeAnnotation.FunctionTypeAnnotation _ _ ->
            False

        TypeAnnotation.Unit ->
            False

        TypeAnnotation.GenericType _ ->
            False


nonFunctionFields : List (Node TypeAnnotation.RecordField) -> List (Node TypeAnnotation)
nonFunctionFields fields =
    fields
        |> List.map Node.value
        |> List.filter
            (\( _, fieldType ) ->
                case Node.value fieldType of
                    TypeAnnotation.FunctionTypeAnnotation _ _ ->
                        False

                    _ ->
                        True
            )
        |> List.map Tuple.second


declaresEffect : Expression.Function -> Bool
declaresEffect function =
    case function.signature of
        Just signature ->
            Types.containsAny (Set.fromList [ "Cmd", "Sub" ]) (Node.value signature).typeAnnotation

        Nothing ->
            False


expressionVisitor : Node Expression -> Context -> ( List (Error {}), Context )
expressionVisitor node context =
    let
        ( withCalls, withHeads ) =
            recordApplication context node

        skipped =
            isAppliedHead withHeads node
    in
    if context.inRendering && not skipped then
        ( errorsFor context node
        , { withCalls
            | pending = recordPending withCalls node
          }
        )

    else
        ( [], withCalls )


recordApplication : Context -> Node Expression -> ( Context, Context )
recordApplication context node =
    case Node.value node of
        Expression.Application (head :: _) ->
            let
                range =
                    Node.range head

                key =
                    ( range.start.row, range.start.column )

                calleeName =
                    case Node.value head of
                        Expression.FunctionOrValue [] name ->
                            Just name

                        _ ->
                            Nothing

                updated =
                    case ( context.currentFunction, calleeName ) of
                        ( Just caller, Just callee ) ->
                            Dict.update caller
                                (\existing -> Just (Set.insert callee (Maybe.withDefault Set.empty existing)))
                                context.calls

                        _ ->
                            context.calls
            in
            ( { context | calls = updated }
            , { context | appliedHeads = Set.insert key context.appliedHeads }
            )

        _ ->
            ( context, context )


isAppliedHead : Context -> Node Expression -> Bool
isAppliedHead context node =
    let
        range =
            Node.range node
    in
    Set.member ( range.start.row, range.start.column ) context.appliedHeads


recordPending : Context -> Node Expression -> Dict String (List ( String, Node Expression ))
recordPending context node =
    case Node.value node of
        Expression.FunctionOrValue [] name ->
            Dict.update name
                (\existing ->
                    Just
                        (( Maybe.withDefault "<top>" context.currentFunction, node )
                            :: Maybe.withDefault [] existing
                        )
                )
                context.pending

        _ ->
            context.pending


errorsFor : Context -> Node Expression -> List (Error {})
errorsFor context node =
    case Node.value node of
        Expression.FunctionOrValue _ _ ->
            ModuleNameLookupTable.moduleNameFor context.lookupTable node
                |> Maybe.map (String.join ".")
                |> Maybe.map
                    (\moduleName ->
                        if List.member moduleName forbiddenModules then
                            [ forbidden context node moduleName ]

                        else
                            []
                    )
                |> Maybe.withDefault []

        _ ->
            []


forbidden : Context -> Node Expression -> String -> Error {}
forbidden context node moduleName =
    Rule.error
        { message = "A rendering function reaches into " ++ moduleName ++ "."
        , details =
            [ "This value contains a rendered type, so it runs on every render."
            , "A fetch or command here fires repeatedly and breaks the single-update-loop invariant."
            , "Move the effect into update, or into the route's `data` BackendTask."
            , "Aliases do not evade this rule: the reference is resolved through the"
            , "module name lookup table, not matched textually."
            ]
        }
        (Node.range node)


effectfulClosure : Context -> Set String
effectfulClosure context =
    let
        step current =
            context.calls
                |> Dict.toList
                |> List.filterMap
                    (\( caller, callees ) ->
                        if Set.isEmpty (Set.intersect callees current) then
                            Nothing

                        else
                            Just caller
                    )
                |> Set.fromList
                |> Set.union current
    in
    fixpoint step context.effectful


fixpoint : (a -> a) -> a -> a
fixpoint step value =
    let
        next =
            step value
    in
    if next == value then
        value

    else
        fixpoint step next


finalEvaluation : Context -> List (Error {})
finalEvaluation context =
    let
        reached =
            effectfulClosure context

        calledByRenderers =
            context.pending
                |> Dict.keys
                |> Set.fromList
                |> Set.intersect reached
                |> Set.toList
    in
    List.concatMap
        (\name ->
            Dict.get name context.pending
                |> Maybe.withDefault []
                |> List.map
                    (\( through, call ) ->
                        Rule.error
                            { message = "`" ++ through ++ "` performs an effect through `" ++ name ++ "`."
                            , details =
                                [ "`" ++ name ++ "` returns a `Cmd`, so calling it from `" ++ through ++ "`"
                                , "fires a request on every render."
                                , "Move the call into update. The indirection does not evade this rule:"
                                , "the helper's return type says it is effectful, and this module's call"
                                , "graph is resolved once the whole module has been read."
                                ]
                            }
                            (Node.range call)
                    )
        )
        calledByRenderers
