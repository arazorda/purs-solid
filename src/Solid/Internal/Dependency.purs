module Solid.Internal.Dependency (class Dependency, class DependencyRep, class Dependencies) where

import Prelude
import Data.Either (Either)
import Data.Generic.Rep (class Generic, Argument, Constructor, NoArguments, Product, Sum)
import Data.Maybe (Maybe)
import Data.Nullable (Nullable)
import Data.Tuple (Tuple)
import Prim.RowList as RL
import Solid.Internal.Id (Id)
import Prim.TypeError (class Fail, Text)
import Solid.Internal.Tracked (Accessor, Async, Memo)

-- | Only evaluated dependencies, including aggregates of several reads.
class Dependency :: Type -> Constraint
class Dependency a

instance Fail (Text "Component memos must stay in their owner") => Dependency (Memo s f a)
else instance Fail (Text "Read the nested Accessor before passing it across a data boundary") => Dependency (Accessor a)
else instance Fail (Text "Await the nested Async before passing it across a data boundary") => Dependency (Async a)
else instance Fail (Text "Pass a computed dependency, not a function") => Dependency (a -> b)
else instance Dependency a => Dependency (Array a)
else instance Dependency a => Dependency (Maybe a)
else instance Dependency a => Dependency (Nullable a)
else instance (Dependency a, Dependency b) => Dependency (Tuple a b)
else instance (Dependency a, Dependency b) => Dependency (Either a b)
else instance (RL.RowToList row fields, Dependencies fields) => Dependency (Record row)
else instance Dependency String
else instance Dependency Boolean
else instance Dependency Char
else instance Dependency Int
else instance Dependency (Id entity)
else instance Dependency Number
else instance Dependency Unit
else instance (Generic a rep, DependencyRep rep) => Dependency a

-- Derive Generic on domain types. Inspect every constructor, including
-- alternatives absent from the current value, without traversing at runtime.
class DependencyRep :: Type -> Constraint
class DependencyRep rep

instance DependencyRep NoArguments
instance Dependency a => DependencyRep (Argument a)
instance DependencyRep fields => DependencyRep (Constructor name fields)
instance (DependencyRep a, DependencyRep b) => DependencyRep (Sum a b)
instance (DependencyRep a, DependencyRep b) => DependencyRep (Product a b)

class Dependencies :: RL.RowList Type -> Constraint
class Dependencies fields

instance Dependencies RL.Nil
instance (Dependency a, Dependencies rest) => Dependencies (RL.Cons label a rest)
