//
//  SimplyTrackMigrationPlan.swift
//  simply-track
//
//  Compatibility aliases for the current schema types.
//

import Foundation

// These aliases let older references continue to compile against the V8 schema.
typealias FoodEntry = SimplyTrackSchemaV8.FoodEntry
typealias FoodCatalogItem = SimplyTrackSchemaV8.FoodCatalogItem
typealias UserProfile = SimplyTrackSchemaV8.UserProfile
typealias WaterEntry = SimplyTrackSchemaV8.WaterEntry
