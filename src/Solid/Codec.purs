-- | Shared schemas for SSR, RPC and application data.
module Solid.Codec (module Schema, derived) where

import Solid.Internal.Schema (class DifferentVersions, class Fields, Codec, DecodeError, Segment(..), array, boolean, constructor, decode, decodeDetailed, decodeKeyedArray, either, encode, fields, generic, int, maybe, migrate, nullary, record, refined, string, sum, versioned, wrapped) as Schema
import Solid.Internal.Serializable (class Serializable, codec)

derived :: forall a. Serializable a => Schema.Codec a
derived = codec
