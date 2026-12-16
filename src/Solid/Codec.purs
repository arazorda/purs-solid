-- | Shared schemas for SSR, RPC and application data.
module Solid.Codec (module Schema, module Wire, derived) where

import Solid.Internal.Schema (class DifferentVersions, class Fields, Codec, DecodeError, Segment(..), array, boolean, constructor, decode, decodeDetailed, decodeKeyedArray, either, encode, fields, generic, imap, int, keyedArray, maybe, migrate, migrateFrom, nullary, object, product, record, refined, string, sum, unit, versioned, wrapped) as Schema
import Solid.Internal.Serializable (class Serializable, class SerializableRep, derivedGeneric) as Wire
import Solid.Internal.Serializable (class Serializable, codec)

derived :: forall a. Serializable a => Schema.Codec a
derived = codec
