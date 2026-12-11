module Factory.NoChildMessage exposing (rule)

{-|

@docs rule

-}

import Elm.Syntax.Declaration as Declaration exposing (Declaration)
import Elm.Syntax.Node as Node exposing (Node)
import Elm.Syntax.Type as Type
import Elm.Syntax.TypeAnnotation as TypeAnnotation exposing (TypeAnnotation)
import Review.ModuleNameLookupTable as ModuleNameLookupTable exposing (ModuleNameLookupTable)
import Review.Rule as Rule exposing (Error, Rule)
import Set exposing (Set)


exemptModules : Set String
exemptModules =
    Set.fromList [ "Shared", "PagesMsg" ]


allowedPayloads : Set String
allowedPayloads =
    Set.fromList
        [ "Domain.Email.Email"
        , "Domain.Money.Money"
        ]


coreModules : Set String
coreModules =
    Set.fromList
        [ "Basics"
        , "String"
        , "Char"
        , "List"
        , "Maybe"
        , "Result"
        , "Dict"
        , "Set"
        , "Array"
        , "Tuple"
        , "Time"
        , "Url"
        , "Json.Decode"
        , "Json.Encode"
        , "RemoteData"
        , "Http"
        , "Bytes"
        , "Regex"
        , "Date"
        , "Task"
        ]


type alias Context =
    { moduleName : String
    , lookupTable : ModuleNameLookupTable
    }


rule : Rule
rule =
    Rule.newProjectRuleSchema "Factory.NoChildMessage" ()
        |> Rule.withModuleVisitor moduleVisitor
        |> Rule.withModuleContextUsingContextCreator
            { fromProjectToModule = fromProjectToModule
            , fromModuleToProject = fromModuleToProject
            , foldProjectContexts = foldProjectContexts
            }
        |> Rule.fromProjectRuleSchema


moduleVisitor :
    Rule.ModuleRuleSchema {} Context
    -> Rule.ModuleRuleSchema { hasAtLeastOneVisitor : () } Context
moduleVisitor schema =
    schema
        |> Rule.withDeclarationEnterVisitor declarationVisitor


fromProjectToModule : Rule.ContextCreator () Context
fromProjectToModule =
    Rule.initContextCreator
        (\moduleName lookupTable _ _ ->
            { moduleName = String.join "." moduleName
            , lookupTable = lookupTable
            }
        )
        |> Rule.withModuleName
        |> Rule.withModuleNameLookupTable
        |> Rule.withFullAst


fromModuleToProject : Rule.ContextCreator Context ()
fromModuleToProject =
    Rule.initContextCreator (\_ -> ())


foldProjectContexts : () -> () -> ()
foldProjectContexts _ _ =
    ()


declarationVisitor : Node Declaration -> Context -> ( List (Error {}), Context )
declarationVisitor node context =
    case Node.value node of
        Declaration.CustomTypeDeclaration custom ->
            if
                Node.value custom.name
                    == "Msg"
                    && not (Set.member context.moduleName exemptModules)
            then
                ( List.concatMap (checkConstructor context) custom.constructors, context )

            else
                ( [], context )

        _ ->
            ( [], context )


checkConstructor : Context -> Node Type.ValueConstructor -> List (Error {})
checkConstructor context constructor =
    let
        value =
            Node.value constructor
    in
    case value.arguments of
        [ single ] ->
            case Node.value single of
                TypeAnnotation.Typed nameNodeTyped _ ->
                    let
                        payloadName =
                            Tuple.second (Node.value nameNodeTyped)
                    in
                    case owningModule context nameNodeTyped of
                        Just owner ->
                            if
                                owner
                                    /= context.moduleName
                                    && not (Set.member owner coreModules)
                            then
                                let
                                    qualified =
                                        owner ++ "." ++ payloadName
                                in
                                if Set.member qualified allowedPayloads then
                                    []

                                else
                                    [ nested value.name owner payloadName qualified ]

                            else
                                []

                        Nothing ->
                            []

                _ ->
                    []

        _ ->
            []


owningModule : Context -> Node ( List String, String ) -> Maybe String
owningModule context node =
    case ModuleNameLookupTable.moduleNameFor context.lookupTable node of
        Just moduleName ->
            let
                owner =
                    String.join "." moduleName
            in
            if owner == "" || owner == context.moduleName then
                Nothing

            else
                Just owner

        Nothing ->
            case Node.value node of
                ( [], _ ) ->
                    Nothing

                ( qualifier, _ ) ->
                    let
                        owner =
                            String.join "." qualifier
                    in
                    if owner == context.moduleName then
                        Nothing

                    else
                        Just owner


nested : Node String -> String -> String -> String -> Error {}
nested nameNode owner payloadName qualified =
    Rule.error
        { message =
            "`"
                ++ Node.value nameNode
                ++ "` carries `"
                ++ qualified
                ++ "`, another module's custom type."
        , details =
            [ "A message that carries another module's custom type can be the nested-component"
            , "shape: the child owns a message type, the parent forwards it, and the child gets a"
            , "lifecycle the flat update loop was supposed to prevent."
            , "If the payload is opaque domain data (an `Email`, an `Id`, a `Money`), add it to"
            , "`allowedPayloads` in this rule — that is a one-line, reviewable statement that the"
            , "type has no view and no update."
            , "If it is a child's message, give the page an update slice over the shared Msg"
            , "instead:  Page.Home.update : Msg -> Model -> ( Model, Cmd Msg )"
            , "This is a lint rule, not a compiler guarantee: Elm does accept the nested shape."
            ]
        }
        (Node.range nameNode)
