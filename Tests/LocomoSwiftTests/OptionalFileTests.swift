//
//  OptionalFileTests.swift
//  LocomoSwiftTests
//

import Foundation
import Testing
import ZIPFoundation
@testable import LocomoSwiftGTFS

@Suite("Optional Files")
struct OptionalFileTests {

    /// Loads the mini feed with other files, from a folder and from a ZIP file
    /// whose files are in a subfolder.
    private func load(mode: Feed.LoadingMode = .strict, with files: [String: String]) async throws -> Feed {
        let folder = try Fixtures.makeTempCopyOfMiniGTFS()
        let zip = folder.appendingPathExtension("zip")
        defer {
            try? FileManager.default.removeItem(at: folder)
            try? FileManager.default.removeItem(at: zip)
        }
        for (name, content) in files {
            try Data(content.utf8).write(to: folder.appendingPathComponent(name))
        }
        try FileManager.default.zipItem(at: folder, to: zip, shouldKeepParent: true)
        let feed = try await Feed(contentsOfURL: folder, mode: mode)
        #expect(try await Feed(contentsOfURL: zip, mode: mode).issues == feed.issues)
        return feed
    }

    // MARK: Contents

    @Test("Every file of the GTFS reference is read, with all its columns")
    func allFiles() async throws {
        let feed = try await load(with: Self.reference)
        #expect(feed.issues.isEmpty)

        #expect(feed.feedInfo?.publisherName == "Metro")
        #expect(feed.feedInfo?.publisherURL == URL(string: "https://metro.example"))
        #expect(feed.feedInfo?.language == "fr")
        #expect(feed.feedInfo?.startDate == ServiceDate("20260101"))
        #expect(feed.feedInfo?.endDate == ServiceDate("20261231"))
        #expect(feed.feedInfo?.version == "v1")
        #expect(feed.frequencies == [Frequency(
            tripID: "T1", startTime: ServiceTime("07:00:00")!, endTime: ServiceTime("09:00:00")!, headway: 300, isExact: true
        )])
        #expect(feed.transfers.map(\.type) == [.minimumTime, .recommended])
        #expect(feed.transfers.map(\.minimumTime) == [180, nil])
        #expect(feed.pathways.first?.mode == .elevator)
        #expect(feed.pathways.first?.isBidirectional == true)
        #expect(feed.pathways.first?.stairCount == -12)
        #expect(feed.pathways.first?.maximumSlope == 0.083)
        #expect(feed.levels.first?.index == -1.5)
        #expect(feed.attributions.first?.isOperator == true)
        #expect(feed.attributions.first?.isProducer == false)
        #expect(feed.licenses.first?.spdxID == "CC-BY-4.0")
        #expect(feed.translations.first?.translation == "Central, \"Station\"")
        #expect(feed.notices.first?.text == "Bar car")
        #expect(feed.noticeAssignments.first?.recordID == "SEG")
        #expect(feed.tripSegments.first?.toStopSequence == 4)

        #expect(feed.fareAttributes.first?.price == Decimal(string: "1.10"))
        #expect(feed.fareAttributes.first?.transfers == nil, "an empty field means that there is no limit")
        #expect(feed.fareRules.first?.containedZoneID == "Z3")
        #expect(feed.fareProducts.first?.amount == Decimal(string: "-0.35"))
        #expect(feed.fareMedia.first?.type == .bankCard)
        #expect(feed.riderCategories.first?.isDefault == true)
        #expect(feed.fareLegRules.first?.priority == 2)
        #expect(feed.fareLegJoinRules.first?.toStopID == "S2")
        #expect(feed.fareTransferRules.first?.transferCount == -1)
        #expect(feed.fareTransferRules.first?.type == .bothLegsAndTransfer)
        #expect(feed.timeframes.map(\.endTime.description) == ["09:00:00", "24:00:00"])
        #expect(feed.areas.first?.name == "Center")
        #expect(feed.areaStops.first?.stopID == "S1")
        #expect(feed.networks.first?.networkID == "NET")
        #expect(feed.networkRoutes.first?.routeID == "R1")

        #expect(feed.locationGroups.first?.name == "Villages")
        #expect(feed.locationGroupStops.first?.stopID == "S1")
        #expect(feed.bookingRules.first?.type == .priorDays)
        #expect(feed.bookingRules.first?.lastTime == ServiceTime("17:00:00"))
        #expect(feed.onDemandZones.map(\.id) == ["zone", "zones"])
        #expect(feed.onDemandZones.first?.name == "North")
        #expect(feed.onDemandZones.first?.polygons.first?.outline.first == .init(latitude: 48, longitude: 2))
        #expect(feed.onDemandZones.last?.polygons.map(\.holes.count) == [0, 1])
    }

    /// Fails if a column is added to a type and not to the test above, or if a
    /// name is misspelled in one of them.
    @Test("The columns are those of the reference")
    func columns() throws {
        func check<Row: FeedRow>(_ type: Row.Type) throws {
            let header = try #require(Self.reference[Row.fileName]?.split(separator: "\n").first)
            #expect(header.split(separator: ",").map(String.init) == Row.columns.map(\.name), "\(Row.fileName)")
        }
        try check(FeedInfo.self); try check(Frequency.self); try check(Transfer.self); try check(Pathway.self)
        try check(StationLevel.self); try check(Attribution.self); try check(FeedLicense.self); try check(Translation.self)
        try check(Notice.self); try check(NoticeAssignment.self); try check(TripSegment.self)
        try check(FareAttribute.self); try check(FareRule.self); try check(FareProduct.self); try check(FareMedia.self)
        try check(RiderCategory.self); try check(FareLegRule.self); try check(FareLegJoinRule.self)
        try check(FareTransferRule.self); try check(FareTimeframe.self); try check(FareArea.self)
        try check(FareAreaStop.self); try check(FareNetwork.self); try check(FareNetworkRoute.self)
        try check(LocationGroup.self); try check(LocationGroupStop.self); try check(BookingRule.self)
    }

    @Test("On-demand stop times are kept apart from the others")
    func onDemandStopTimes() throws {
        let stopTimes = try StopTimes(from: """
        trip_id,stop_id,location_group_id,location_id,stop_sequence,arrival_time,departure_time,\
        start_pickup_drop_off_window,end_pickup_drop_off_window,pickup_booking_rule_id,drop_off_booking_rule_id
        BUS,A,,,1,08:00:00,08:00:00,,,,
        TAXI,,villages,,1,,,08:00:00,18:00:00,B1,
        TAXI,,,zone,2,,,08:00:00,18:00:00,,B2
        """)
        #expect(stopTimes.count == 3)
        #expect(stopTimes.onDemand.map(\.id) == stopTimes.dropFirst().map(\.id))
        #expect(stopTimes.onDemand.map(\.locationGroupID) == ["villages", nil])
        #expect(stopTimes.onDemand.map(\.zoneID) == [nil, "zone"])
        #expect(stopTimes.onDemand.map(\.windowEnd) == [ServiceTime("18:00:00"), ServiceTime("18:00:00")])
        #expect(stopTimes.onDemand.map(\.pickupBookingRuleID) == ["B1", nil])
        #expect(stopTimes.onDemand.map(\.dropOffBookingRuleID) == [nil, "B2"])
    }

    @Test("A route gives its fare network")
    func routeNetwork() throws {
        #expect(try Routes(from: "route_id,route_type,network_id\nR,3,NET\nS,3,").map(\.networkID) == ["NET", nil])
    }

    // MARK: Problems

    @Test("A damaged file does not prevent the others from loading")
    func damagedFiles() async throws {
        let files = [
            "transfers.txt": "from_stop_id,to_stop_id,transfer_type,min_transfer_time\nA,B,9,60\nA,C,2,soon\nA,D,2,90\n",
            "frequencies.txt": "trip_id,start_time,end_time,headway_secs\nT,07:00:00,09:00:00,0\nT,7h,09:00:00,300\nT,07:00:00,09:00:00,300\n",
            "levels.txt": "level_name\nHall\n",
            "locations.geojson": #"{"type":"FeatureCollection","features":[{"id":"bad","geometry":{"type":"Point","coordinates":[2,48]}},"#
                + #"{"id":"good","geometry":{"type":"Polygon","coordinates":[[[2,48],[3,48],[3,49],[2,48]]]}}]}"#,
        ]
        let feed = try await load(mode: .lenient, with: files)
        #expect(feed.transfers.map(\.type) == [.recommended, .minimumTime, .minimumTime])
        #expect(feed.transfers.map(\.minimumTime) == [60, nil, 90])
        #expect(feed.frequencies.map(\.headway) == [300], "a trip cannot run every 0 seconds")
        #expect(feed.levels.isEmpty)
        #expect(feed.onDemandZones.map(\.id) == ["good"])

        let found = Set(feed.issues.map { "\($0.file) \($0.kind.rawValue) \($0.column ?? "")" })
        #expect(found.isSuperset(of: [
            "transfers.txt invalidValue transfer_type", "transfers.txt invalidValue min_transfer_time",
            "frequencies.txt skippedRow headway_secs", "frequencies.txt skippedRow start_time",
            "levels.txt missingColumn level_id", "locations.geojson skippedRow ",
        ]))
        for name in ["frequencies.txt", "levels.txt", "locations.geojson"] {
            await #expect(throws: FeedIssue.self, "\(name)") { try await load(with: [name: files[name]!]) }
        }
    }

    @Test("Files that are not JSON or are empty")
    func unreadableFiles() async throws {
        let feed = try await load(mode: .lenient, with: ["locations.geojson": "<html>", "transfers.txt": "", "pathways.txt": "\n"])
        #expect(feed.issues.filter { $0.file == "locations.geojson" }.map(\.kind) == [.unreadableFile])
        #expect(feed.onDemandZones.isEmpty && feed.transfers.isEmpty && feed.pathways.isEmpty)
    }

    @Test("A file that LocomoSwift does not read is listed, in both modes", arguments: [Feed.LoadingMode.lenient, .strict])
    func unsupportedFiles(mode: Feed.LoadingMode) async throws {
        let feed = try await load(mode: mode, with: [
            "vehicles.txt": "vehicle_id\n1\n", "New_File.geojson": "{}", "Transfers.TXT": "from_stop_id,to_stop_id,transfer_type\nA,B,0\n",
            "README.md": "", "license.pdf": "", ".DS_Store": "", "._stops.txt": "",
        ])
        #expect(feed.issues.map(\.description) == ["New_File.geojson: unsupportedFile", "vehicles.txt: unsupportedFile"])
        #expect(feed.transfers.count == 1, "the case of names does not matter")
        #expect(!feed.stops.isEmpty)
    }

    // MARK: Data

    /// All the files of the reference that few feeds have, with all their
    /// columns in the order of the types.
    private static let reference = [
        "feed_info.txt": """
        feed_publisher_name,feed_publisher_url,feed_lang,default_lang,feed_start_date,feed_end_date,feed_version,feed_contact_email,feed_contact_url
        Metro,https://metro.example,fr,en,20260101,20261231,v1,data@metro.example,https://metro.example/data
        """,
        "frequencies.txt": "trip_id,start_time,end_time,headway_secs,exact_times\nT1,07:00:00,09:00:00,300,1",
        "transfers.txt": """
        from_stop_id,to_stop_id,from_route_id,to_route_id,from_trip_id,to_trip_id,transfer_type,min_transfer_time
        S1,S2,R1,R2,T1,T2,2,180
        S1,S3,,,,,,
        """,
        "pathways.txt": """
        pathway_id,from_stop_id,to_stop_id,pathway_mode,is_bidirectional,length,traversal_time,stair_count,max_slope,min_width,signposted_as,reversed_signposted_as
        P1,S1,S2,5,1,12.5,40,-12,0.083,1.2,Platform 2,Exit
        """,
        "levels.txt": "level_id,level_index,level_name\nL1,-1.5,Mezzanine",
        "attributions.txt": """
        attribution_id,agency_id,route_id,trip_id,organization_name,is_producer,is_operator,is_authority,attribution_url,attribution_email,attribution_phone
        1,,R1,,Metro,0,1,,https://metro.example,a@metro.example,+33 1
        """,
        "licenses.txt": "licensed_table_name,license_spdx_id,custom_license_url\nstops,CC-BY-4.0,\n,,https://metro.example/license",
        "translations.txt": """
        table_name,field_name,language,translation,record_id,record_sub_id,field_value
        stops,stop_name,en,"Central, ""Station""\",S1,,
        """,
        "notices.txt": "notice_id,display_text\nN1,Bar car",
        "notice_assignments.txt": "notice_id,table_name,record_id\nN1,trip_segments,SEG",
        "trip_segments.txt": "trip_segment_id,trip_id,from_stop_sequence,to_stop_sequence\nSEG,T1,1,4",
        "fare_attributes.txt": "fare_id,price,currency_type,payment_method,transfers,agency_id,transfer_duration\nF1,1.10,EUR,1,,A1,3600",
        "fare_rules.txt": "fare_id,route_id,origin_id,destination_id,contains_id\nF1,R1,Z1,Z2,Z3",
        "fare_products.txt": "fare_product_id,fare_product_name,rider_category_id,fare_media_id,amount,currency\nFP,Transfer,adult,card,-0.35,EUR",
        "fare_media.txt": "fare_media_id,fare_media_name,fare_media_type\ncard,Bank card,3",
        "rider_categories.txt": "rider_category_id,rider_category_name,is_default_fare_category,eligibility_url\nadult,Adult,1,https://metro.example/adult",
        "fare_leg_rules.txt": """
        leg_group_id,network_id,from_area_id,to_area_id,from_timeframe_group_id,to_timeframe_group_id,fare_product_id,rule_priority
        LEG,NET,A1,A2,PEAK,PEAK,FP,2
        """,
        "fare_leg_join_rules.txt": "from_network_id,to_network_id,from_stop_id,to_stop_id\nNET,NET,S1,S2",
        "fare_transfer_rules.txt": """
        from_leg_group_id,to_leg_group_id,transfer_count,duration_limit,duration_limit_type,fare_transfer_type,fare_product_id
        LEG,LEG,-1,3600,2,1,FP
        """,
        "timeframes.txt": "timeframe_group_id,start_time,end_time,service_id\nPEAK,07:00:00,09:00:00,WEEK\nALL,,,WEEK",
        "areas.txt": "area_id,area_name\nA1,Center",
        "stop_areas.txt": "area_id,stop_id\nA1,S1",
        "networks.txt": "network_id,network_name\nNET,Metro",
        "route_networks.txt": "network_id,route_id\nNET,R1",
        "location_groups.txt": "location_group_id,location_group_name\nG1,Villages",
        "location_group_stops.txt": "location_group_id,stop_id\nG1,S1",
        "booking_rules.txt": """
        booking_rule_id,booking_type,prior_notice_duration_min,prior_notice_duration_max,prior_notice_last_day,prior_notice_last_time,\
        prior_notice_start_day,prior_notice_start_time,prior_notice_service_id,message,pickup_message,drop_off_message,phone_number,info_url,booking_url
        B1,2,,,1,17:00:00,7,00:00:00,WEEK,Call us,,,+33 1,https://metro.example/info,https://metro.example/book
        """,
        "locations.geojson": """
        {"type": "FeatureCollection", "features": [
          {"type": "Feature", "id": "zone", "properties": {"stop_name": "North"},
           "geometry": {"type": "Polygon", "coordinates": [[[2, 48], [3, 48], [3, 49], [2, 48]]]}},
          {"type": "Feature", "id": "zones", "properties": {},
           "geometry": {"type": "MultiPolygon", "coordinates": [
             [[[2, 48], [3, 48], [3, 49], [2, 48]]],
             [[[4, 48], [6, 48], [6, 50], [4, 48]], [[5, 48.2], [5.5, 48.2], [5.5, 48.9], [5, 48.2]]]]}}
        ]}
        """,
    ]
}
