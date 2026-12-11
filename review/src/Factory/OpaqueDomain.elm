module Factory.OpaqueDomain exposing (rule)

{-|

@docs rule

-}

import Elm.Syntax.Declaration as Declaration exposing (Declaration)
import Elm.Syntax.Exposing as Exposing exposing (Exposing)
import Elm.Syntax.Module as Module
import Elm.Syntax.Node as Node exposing (Node)
import Review.Rule as Rule exposing (Error, Rule)


rule : Rule
rule =
    Rule.newProjectRuleSchema "Factory.OpaqueDomain" ()
        |> Rule.withModuleVisitor moduleVisitor
        |> Rule.withModuleContextUsingContextCreator
            { fromProjectToModule = fromProjectToModule
            , fromModuleToProject = fromModuleToProject
            , foldProjectContexts = foldProjectContexts
            }
        |> Rule.fromProjectRuleSchema


type alias Context =
    { moduleName : String
    , exposesAnything : Bool
    , constructorsExposed : List String
    }


type alias ProjectContext =
    ()


moduleVisitor :
    Rule.ModuleRuleSchema {} Context
    -> Rule.ModuleRuleSchema { hasAtLeastOneVisitor : () } Context
moduleVisitor schema =
    schema
        |> Rule.withModuleDefinitionVisitor moduleDefinitionVisitor
        |> Rule.withDeclarationEnterVisitor declarationVisitor


fromProjectToModule : Rule.ContextCreator ProjectContext Context
fromProjectToModule =
    Rule.initContextCreator
        (\moduleName _ ->
            { moduleName = String.join "." moduleName
            , exposesAnything = False
            , constructorsExposed = []
            }
        )
        |> Rule.withModuleName


fromModuleToProject : Rule.ContextCreator Context ProjectContext
fromModuleToProject =
    Rule.initContextCreator (\_ -> ())


foldProjectContexts : ProjectContext -> ProjectContext -> ProjectContext
foldProjectContexts _ _ =
    ()


isDomainModule : String -> Bool
isDomainModule name =
    String.startsWith "Domain." name


moduleDefinitionVisitor : Node Module.Module -> Context -> ( List (Error {}), Context )
moduleDefinitionVisitor node context =
    let
        exposingList =
            case Module.exposingList (Node.value node) of
                Exposing.All _ ->
                    Nothing

                Exposing.Explicit items ->
                    Just items
    in
    case exposingList of
        Nothing ->
            ( [], { context | exposesAnything = True } )

        Just items ->
            ( []
            , { context
                | constructorsExposed =
                    List.filterMap
                        (\item ->
                            case Node.value item of
                                Exposing.TypeExpose exposed ->
                                    Maybe.map (\_ -> exposed.name) exposed.open

                                _ ->
                                    Nothing
                        )
                        items
              }
            )


declarationVisitor : Node Declaration -> Context -> ( List (Error {}), Context )
declarationVisitor node context =
    case Node.value node of
        Declaration.CustomTypeDeclaration custom ->
            let
                typeName =
                    Node.value custom.name
            in
            if isDomainModule context.moduleName && List.member typeName context.constructorsExposed then
                ( [ Rule.error
                        { message =
                            "`"
                                ++ context.moduleName
                                ++ "` exposes the constructor of `"
                                ++ typeName
                                ++ "`."
                        , details =
                            [ "An opaque domain type is Box 3 only while its constructor is unexposed."
                            , "`exposing (" ++ typeName ++ "(..))` is a two-character diff that moves the"
                            , "guarantee to Box 1: any view or decoder can then forge a value the type"
                            , "was supposed to make impossible."
                            , "Expose the type and its smart constructor instead:"
                            , "`exposing (" ++ typeName ++ ", fromString, toString)`."
                            ]
                        }
                        (Node.range custom.name)
                  ]
                , context
                )

            else
                ( [], context )

        _ ->
            ( [], context )
