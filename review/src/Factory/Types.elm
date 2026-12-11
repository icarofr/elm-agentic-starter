module Factory.Types exposing (containsAny, foreignRenderTypeNames, typeOfDeclaration)

{-|

@docs containsAny, foreignRenderTypeNames, typeOfDeclaration

-}

import Elm.Syntax.Declaration as Declaration exposing (Declaration)
import Elm.Syntax.Node as Node exposing (Node(..))
import Elm.Syntax.TypeAnnotation as TypeAnnotation exposing (TypeAnnotation)
import Set exposing (Set)


typeOfDeclaration : Node Declaration -> Maybe (Node TypeAnnotation)
typeOfDeclaration declaration =
    case Node.value declaration of
        Declaration.AliasDeclaration alias ->
            Just alias.typeAnnotation

        _ ->
            Nothing


containsAny : Set String -> Node TypeAnnotation -> Bool
containsAny names annotation =
    case Node.value annotation of
        TypeAnnotation.FunctionTypeAnnotation from to ->
            containsAny names from || containsAny names to

        TypeAnnotation.Typed (Node _ ( _, typeName )) args ->
            Set.member typeName names || List.any (containsAny names) args

        TypeAnnotation.Tupled members ->
            List.any (containsAny names) members

        TypeAnnotation.Record fields ->
            recordContains names fields

        TypeAnnotation.GenericRecord _ fields ->
            recordContains names (Node.value fields)

        TypeAnnotation.Unit ->
            False

        TypeAnnotation.GenericType _ ->
            False


recordContains : Set String -> List (Node TypeAnnotation.RecordField) -> Bool
recordContains names fields =
    fields
        |> List.map Node.value
        |> List.map (\( _, fieldType ) -> fieldType)
        |> List.any (containsAny names)


foreignRenderTypeNames : Set String
foreignRenderTypeNames =
    Set.fromList
        [ "Html"
        , "Element"
        , "Attribute"
        ]
