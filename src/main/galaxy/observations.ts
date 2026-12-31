// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import type { JournalRecord, Scan } from "../ed-journal/index.ts";
import { id as gameId, known } from "../ids.ts";
import type { SqlValue, Write } from "../sqlite/protocol.ts";

/** Journal events supplying persistent exploration data. */
export const scanEvents = [
    "Scan", "ScanBaryCentre", "FSSBodySignals", "SAASignalsFound", "SAAScanComplete", "ScanOrganic", "CodexEntry",
    "DiscoveryScan", "FSSDiscoveryScan", "FSSAllBodiesFound", "NavBeaconScan"
] as const;

type Observation = JournalRecord<typeof scanEvents[number]>["data"];

function bit(value?: boolean): number | null {
    return value == null ? null : Number(value);
}

// All identifiers here are static schema constants. Missing measurements never erase a previous value.
function upsert(table: string, keys: string, fields: string, dated = true): string {
    const values = fields.trim().split(/\s+/);
    const columns = [ ...keys.split(" "), ...values ];
    const updates = values.map(field => `${field}=coalesce(excluded.${field},${field})`);
    const condition = dated ? ` WHERE ${table}.updated_at IS NULL OR excluded.updated_at >= ${table}.updated_at` : "";
    return `INSERT INTO ${table} (${columns.join(",")}) VALUES (${columns.map(() => "?").join(",")})
        ON CONFLICT DO UPDATE SET ${updates.join(",")}${condition}`;
}

const bodyKey = "system_address body_id";
const orbitFields = "semi_major_axis eccentricity orbital_inclination periapsis orbital_period ascending_node mean_anomaly anomaly_epoch";
const barycentre = upsert("body", bodyKey, `kind updated_at ${orbitFields}`);
const body = upsert("body", bodyKey, `name kind scan_type updated_at ${orbitFields}
    distance_ls radius rotation_period surface_temperature axial_tilt
    star_type subclass stellar_mass absolute_magnitude age_my luminosity
    planet_class tidal_lock terraform_state atmosphere atmosphere_type volcanism mass_em surface_gravity
    surface_pressure landable reserve_level ice metal rock`);
const bodyStub = `INSERT INTO body (system_address,body_id,name) VALUES (?,?,?)
    ON CONFLICT DO UPDATE SET name=excluded.name WHERE body.name IS NULL AND excluded.name IS NOT NULL`;
const systemScan = upsert("commander_system", "fid system_address",
    "progress body_count non_body_count found_count discovery_bodies beacon_bodies updated_at");
const signal = `INSERT INTO body_signal(system_address,body_id,type,name,count,dss,updated_at)
    VALUES (?,?,?,?,?,?,?) ON CONFLICT DO UPDATE SET name=coalesce(excluded.name,name),
    count=excluded.count, dss=max(dss,excluded.dss), updated_at=excluded.updated_at WHERE excluded.updated_at >= updated_at`;
const genus = upsert("body_genus", `${bodyKey} genus`, "name", false);
const organic = upsert("organic_scan", `fid ${bodyKey} species variant scan_type`,
    "genus genus_name species_name variant_name was_logged updated_at");
const codex = upsert("codex_entry", `fid ${bodyKey} entry_id`, `name local_name category category_name subcategory subcategory_name
    region region_name latitude longitude destination destination_name is_new voucher_amount new_traits updated_at`);

const personalScan = `INSERT INTO commander_body
    (fid,system_address,body_id,first_scan,last_scan,scan_type,detailed,was_discovered,was_mapped,was_footfalled)
    VALUES (?,?,?,?,?,?,?,?,?,?) ON CONFLICT DO UPDATE SET
    first_scan=min(coalesce(first_scan,excluded.first_scan),excluded.first_scan),
    last_scan=max(coalesce(last_scan,excluded.last_scan),excluded.last_scan),
    detailed=max(coalesce(detailed,0),excluded.detailed),
    scan_type=coalesce(excluded.scan_type,scan_type),
    was_discovered=coalesce(was_discovered,excluded.was_discovered),
    was_mapped=coalesce(was_mapped,excluded.was_mapped),
    was_footfalled=coalesce(was_footfalled,excluded.was_footfalled)`;
const mapped = `INSERT INTO commander_body(fid,system_address,body_id,mapped_at,probes_used,efficiency_target)
    VALUES (?,?,?,?,?,?) ON CONFLICT DO UPDATE SET
    mapped_at=excluded.mapped_at, probes_used=coalesce(excluded.probes_used,probes_used),
    efficiency_target=coalesce(excluded.efficiency_target,efficiency_target)
    WHERE mapped_at IS NULL OR excluded.mapped_at >= mapped_at`;

/** Upsert a supplied list and remove obsolete members. Missing lists leave prior observations intact. */
function listWriter(table: string, fields: string) {
    const columns = fields.split(" ");
    const updates = columns.slice(1).map(column => `${column}=excluded.${column}`);
    const current = "system_address=? AND body_id=? AND updated_at=?";
    const insert = `INSERT INTO ${table}(system_address,body_id,${columns.join(",")})
        SELECT system_address,body_id,${columns.map(() => "?").join(",")} FROM body
        WHERE ${current} ON CONFLICT DO UPDATE SET ${updates.join(",")}`;
    const prune = `DELETE FROM ${table} WHERE system_address=? AND body_id=?
        AND EXISTS (SELECT 1 FROM body WHERE ${current})`;
    return <T>(writes: Write[], key: bigint[], time: string, items: T[] | undefined, values: (item: T, index: number) => SqlValue[]): void => {
        if (items == null) {
            return;
        }
        const keys: SqlValue[] = [];
        for (const [ index, item ] of items.entries()) {
            const row = values(item, index);
            keys.push(row[0]);
            writes.push([ insert, [ ...row, ...key, time ] ]);
        }
        const missing = keys.length === 0 ? "" : ` AND ${columns[0]} NOT IN (${keys.map(() => "?").join(",")})`;
        writes.push([ prune + missing, [ ...key, ...key, time, ...keys ] ]);
    };
}

const parents = listWriter("body_parent", "depth kind parent_id");
const rings = listWriter("body_ring", "name ring_class mass_mt inner_radius outer_radius");
const materials = listWriter("body_material", "name percent");
const gases = listWriter("body_gas", "name percent");

function measurements(writes: Write[], key: bigint[], fid: string | null, scan: Scan, orbit: SqlValue[]): void {
    const star = scan.StarType == null ? undefined : scan;
    const planet = scan.PlanetClass == null ? undefined : scan;
    const physical = star ?? planet;
    let kind: string | null = null;
    if (star != null) {
        kind = "Star";
    } else if (planet != null) {
        kind = "Planet";
    } else if (scan.BodyName?.endsWith(" Ring")) {
        kind = "Ring";
    } else if (/ Belt Cluster \d+$/.test(scan.BodyName)) {
        kind = "BeltCluster";
    }
    const time = scan.timestamp;
    writes.push([ body, [
        ...key, scan.BodyName ?? null, kind, scan.ScanType ?? null, time, ...orbit,
        scan.DistanceFromArrivalLS ?? null, physical?.Radius ?? null, physical?.RotationPeriod ?? null,
        physical?.SurfaceTemperature ?? null, scan.AxialTilt ?? null, star?.StarType ?? null, star?.Subclass ?? null,
        star?.StellarMass ?? null, star?.AbsoluteMagnitude ?? null, star?.Age_MY ?? null, star?.Luminosity ?? null,
        planet?.PlanetClass ?? null, bit(planet?.TidalLock), planet?.TerraformState ?? null, planet?.Atmosphere ?? null,
        planet?.AtmosphereType ?? null, planet?.Volcanism ?? null, planet?.MassEM ?? null, planet?.SurfaceGravity ?? null,
        planet?.SurfacePressure ?? null, bit(planet?.Landable), planet?.ReserveLevel ?? null, planet?.Composition?.Ice ?? null,
        planet?.Composition?.Metal ?? null, planet?.Composition?.Rock ?? null
    ] ]);
    parents(writes, key, time, scan.Parents?.filter(parent => known(Object.values(parent)[0])), (parent, depth) => {
        const [ kind, id ] = Object.entries(parent)[0];
        return [ depth, kind, gameId(id) ];
    });
    rings(writes, key, time, scan.Rings, ring => [ ring.Name, ring.RingClass, ring.MassMT, ring.InnerRad, ring.OuterRad ]);
    materials(writes, key, time, planet?.Materials, item => [ item.Name, item.Percent ]);
    gases(writes, key, time, planet?.AtmosphereComposition, item => [ item.Name, item.Percent ]);
    if (scan.ScanType !== "NavBeaconDetail") {
        writes.push([ personalScan, [ fid, ...key, time, time, scan.ScanType ?? null, Number(scan.ScanType === "Detailed"),
            bit(scan.WasDiscovered), bit(scan.WasMapped), bit(scan.WasFootfalled) ] ]);
    }
}

/**
 * Produces relational updates for a scan with a known system address.
 *
 * @param data    - Journal observation.
 * @param address - Explicit or confirmed arrival address.
 * @param fid     - Commander's Frontier ID, when available.
 * @returns Ordered updates. An empty list means the required body ID was missing.
 */
export function observationWrites(data: Observation, address: bigint, fid: string | null): Write[] {
    const time = data.timestamp;
    switch (data.event) {
        case "DiscoveryScan":
        case "FSSDiscoveryScan":
        case "FSSAllBodiesFound":
        case "NavBeaconScan":
            return [ [ systemScan, [ fid, address,
                data.event === "FSSDiscoveryScan" ? data.Progress : null,
                data.event === "FSSDiscoveryScan" ? data.BodyCount : null,
                data.event === "FSSDiscoveryScan" ? data.NonBodyCount : null,
                data.event === "FSSAllBodiesFound" ? data.Count : null,
                data.event === "DiscoveryScan" ? data.Bodies : null,
                data.event === "NavBeaconScan" ? data.NumBodies : null, time
            ] ] ];
    }

    const id = gameId(data.event === "ScanOrganic" ? data.Body : data.BodyID);
    if (id == null || (data.event === "CodexEntry" && !known(data.EntryID))) {
        return [];
    }
    const key = [ address, id ];
    const writes: Write[] = [];
    if (data.event === "Scan" || data.event === "ScanBaryCentre") {
        const orbit = [ data.SemiMajorAxis ?? null, data.Eccentricity ?? null, data.OrbitalInclination ?? null, data.Periapsis ?? null,
            data.OrbitalPeriod ?? null, data.AscendingNode ?? null, data.MeanAnomaly ?? null, data.MeanAnomaly == null ? null : time ];
        if (data.event === "Scan") {
            measurements(writes, key, fid, data, orbit);
        } else {
            writes.push([ barycentre, [ ...key, "Barycentre", time, ...orbit ] ]);
        }
        return writes;
    }
    const name = "BodyName" in data ? data.BodyName : null;
    writes.push([ bodyStub, [ ...key, name ] ]);
    switch (data.event) {
        case "SAAScanComplete":
            writes.push([ mapped, [ fid, ...key, time, data.ProbesUsed ?? null, data.EfficiencyTarget ?? null ] ]);
            break;
        case "FSSBodySignals":
        case "SAASignalsFound": {
            const dss = data.event === "SAASignalsFound";
            for (const item of data.Signals) {
                writes.push([ signal, [ ...key, item.Type, item.Type_Localised ?? null, item.Count, Number(dss), time ] ]);
            }
            if (data.event === "SAASignalsFound") {
                for (const item of data.Genuses ?? []) {
                    writes.push([ genus, [ ...key, item.Genus, item.Genus_Localised ?? null ] ]);
                }
                if (name?.endsWith(" Ring")) {
                    writes.push([ mapped, [ fid, ...key, time, null, null ] ]);
                }
            }
            break;
        }
        case "ScanOrganic":
            writes.push([ organic, [ fid, ...key, data.Species, data.Variant ?? null, data.ScanType, data.Genus,
                data.Genus_Localised ?? null, data.Species_Localised ?? null, data.Variant_Localised ?? null, bit(data.WasLogged), time ] ]);
            break;
        case "CodexEntry":
            writes.push([ codex, [ fid, ...key, gameId(data.EntryID), data.Name, data.Name_Localised ?? null, data.Category,
                data.Category_Localised ?? null, data.SubCategory, data.SubCategory_Localised ?? null, data.Region, data.Region_Localised ?? null,
                data.Latitude ?? null, data.Longitude ?? null, data.NearestDestination ?? null, data.NearestDestination_Localised ?? null,
                bit(data.IsNewEntry), data.VoucherAmount ?? null, bit(data.NewTraitsDiscovered), time ] ]);
            for (const trait of data.Traits ?? []) {
                writes.push([ "INSERT INTO codex_trait VALUES (?,?,?,?) ON CONFLICT DO NOTHING", [ ...key, gameId(data.EntryID), trait ] ]);
            }
            break;
    }
    return writes;
}
