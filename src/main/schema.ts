// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

// While prototyping, edit version 1 in place and rebuild the local database after schema changes.
export const migrations = [ `
    CREATE TABLE system (
        address INTEGER PRIMARY KEY,
        name TEXT COLLATE NOCASE,
        x REAL, y REAL, z REAL,
        star_class TEXT,
        updated_at TEXT NOT NULL
    ) STRICT;
    CREATE INDEX system_name ON system(name);

    CREATE TABLE commander (
        fid TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        session_id TEXT REFERENCES game_session(id),
        credits INTEGER, loan INTEGER,
        mode TEXT, private_group TEXT, game_version TEXT, build TEXT, language TEXT, horizons INTEGER, odyssey INTEGER,
        activity TEXT, active_ship_id INTEGER, vehicle TEXT, on_foot INTEGER, taxi INTEGER, multicrew INTEGER, landed INTEGER, dead INTEGER,
        system_address INTEGER REFERENCES system(address),
        body_id INTEGER, body_name TEXT, latitude REAL, longitude REAL,
        station_id INTEGER, station_name TEXT, station_type TEXT, carrier_address INTEGER, docked INTEGER,
        suit_id INTEGER, loadout_id INTEGER,
        power TEXT, power_rank INTEGER, merits INTEGER, votes INTEGER, pledged_seconds INTEGER,
        squadron TEXT, squadron_id INTEGER, squadron_rank INTEGER, squadron_rank_name TEXT
    ) STRICT;

    CREATE TABLE journal_read (
        id INTEGER PRIMARY KEY CHECK(id = 1),
        file TEXT NOT NULL,
        offset INTEGER NOT NULL,
        line INTEGER NOT NULL,
        commander_fid TEXT REFERENCES commander(fid),
        system_address INTEGER REFERENCES system(address),
        system_name TEXT,
        telepresence INTEGER NOT NULL DEFAULT 0
    ) STRICT;

    CREATE TABLE body (
        system_address INTEGER NOT NULL REFERENCES system(address),
        body_id INTEGER NOT NULL,
        name TEXT COLLATE NOCASE,
        kind TEXT,
        scan_type TEXT,
        distance_ls REAL,
        star_type TEXT,
        subclass INTEGER,
        stellar_mass REAL,
        radius REAL,
        absolute_magnitude REAL,
        age_my INTEGER,
        surface_temperature REAL,
        luminosity TEXT,
        semi_major_axis REAL,
        eccentricity REAL,
        orbital_inclination REAL,
        periapsis REAL,
        orbital_period REAL,
        ascending_node REAL,
        mean_anomaly REAL,
        anomaly_epoch TEXT,
        rotation_period REAL,
        axial_tilt REAL,
        tidal_lock INTEGER,
        terraform_state TEXT,
        planet_class TEXT,
        atmosphere TEXT,
        atmosphere_type TEXT,
        volcanism TEXT,
        mass_em REAL,
        surface_gravity REAL,
        surface_pressure REAL,
        landable INTEGER,
        reserve_level TEXT,
        ice REAL, metal REAL, rock REAL,
        updated_at TEXT,
        PRIMARY KEY(system_address, body_id)
    ) STRICT, WITHOUT ROWID;
    CREATE INDEX body_name ON body(name);

    -- A scan may include the whole chain even when none of the parents has been scanned.
    CREATE TABLE body_parent (
        system_address INTEGER NOT NULL, body_id INTEGER NOT NULL,
        depth INTEGER NOT NULL, kind TEXT NOT NULL, parent_id INTEGER NOT NULL,
        PRIMARY KEY(system_address, body_id, depth),
        FOREIGN KEY(system_address, body_id) REFERENCES body ON DELETE CASCADE
    ) STRICT, WITHOUT ROWID;

    CREATE TABLE body_ring (
        system_address INTEGER NOT NULL, body_id INTEGER NOT NULL,
        name TEXT NOT NULL, ring_class TEXT NOT NULL, mass_mt REAL, inner_radius REAL, outer_radius REAL,
        PRIMARY KEY(system_address, body_id, name),
        FOREIGN KEY(system_address, body_id) REFERENCES body ON DELETE CASCADE
    ) STRICT, WITHOUT ROWID;

    CREATE TABLE body_material (
        system_address INTEGER NOT NULL, body_id INTEGER NOT NULL,
        name TEXT NOT NULL, percent REAL NOT NULL,
        PRIMARY KEY(system_address, body_id, name),
        FOREIGN KEY(system_address, body_id) REFERENCES body ON DELETE CASCADE
    ) STRICT, WITHOUT ROWID;

    CREATE TABLE body_gas (
        system_address INTEGER NOT NULL, body_id INTEGER NOT NULL,
        name TEXT NOT NULL, percent REAL NOT NULL,
        PRIMARY KEY(system_address, body_id, name),
        FOREIGN KEY(system_address, body_id) REFERENCES body ON DELETE CASCADE
    ) STRICT, WITHOUT ROWID;

    CREATE TABLE body_signal (
        system_address INTEGER NOT NULL, body_id INTEGER NOT NULL,
        type TEXT NOT NULL, name TEXT, count INTEGER NOT NULL, dss INTEGER NOT NULL,
        updated_at TEXT NOT NULL,
        PRIMARY KEY(system_address, body_id, type),
        FOREIGN KEY(system_address, body_id) REFERENCES body ON DELETE CASCADE
    ) STRICT, WITHOUT ROWID;

    CREATE TABLE body_genus (
        system_address INTEGER NOT NULL, body_id INTEGER NOT NULL,
        genus TEXT NOT NULL, name TEXT,
        PRIMARY KEY(system_address, body_id, genus),
        FOREIGN KEY(system_address, body_id) REFERENCES body ON DELETE CASCADE
    ) STRICT, WITHOUT ROWID;

    -- Older journals can contain measurements without a Frontier ID.
    CREATE TABLE commander_system (
        fid TEXT REFERENCES commander(fid), system_address INTEGER NOT NULL REFERENCES system(address),
        progress REAL, body_count INTEGER, non_body_count INTEGER, found_count INTEGER,
        discovery_bodies INTEGER, beacon_bodies INTEGER, updated_at TEXT NOT NULL
    ) STRICT;
    CREATE UNIQUE INDEX commander_system_key ON commander_system(ifnull(fid,''), system_address);

    CREATE TABLE commander_body (
        fid TEXT REFERENCES commander(fid), system_address INTEGER NOT NULL, body_id INTEGER NOT NULL,
        first_scan TEXT, last_scan TEXT, scan_type TEXT, detailed INTEGER, was_discovered INTEGER, was_mapped INTEGER, was_footfalled INTEGER,
        mapped_at TEXT, probes_used INTEGER, efficiency_target INTEGER,
        FOREIGN KEY(system_address, body_id) REFERENCES body ON DELETE CASCADE
    ) STRICT;
    CREATE UNIQUE INDEX commander_body_key ON commander_body(ifnull(fid,''), system_address, body_id);

    CREATE TABLE organic_scan (
        fid TEXT REFERENCES commander(fid), system_address INTEGER NOT NULL, body_id INTEGER NOT NULL,
        genus TEXT NOT NULL, genus_name TEXT, species TEXT NOT NULL, species_name TEXT,
        variant TEXT, variant_name TEXT, scan_type TEXT NOT NULL, was_logged INTEGER, updated_at TEXT NOT NULL,
        FOREIGN KEY(system_address, body_id) REFERENCES body ON DELETE CASCADE
    ) STRICT;
    CREATE UNIQUE INDEX organic_scan_key ON organic_scan(ifnull(fid,''), system_address, body_id, species, ifnull(variant,''), scan_type);

    CREATE TABLE codex_entry (
        fid TEXT REFERENCES commander(fid), system_address INTEGER NOT NULL, body_id INTEGER NOT NULL,
        entry_id INTEGER NOT NULL, name TEXT, local_name TEXT, category TEXT, category_name TEXT,
        subcategory TEXT, subcategory_name TEXT, region TEXT, region_name TEXT,
        latitude REAL, longitude REAL, destination TEXT, destination_name TEXT,
        is_new INTEGER, voucher_amount INTEGER, new_traits INTEGER, updated_at TEXT NOT NULL,
        FOREIGN KEY(system_address, body_id) REFERENCES body ON DELETE CASCADE
    ) STRICT;
    CREATE UNIQUE INDEX codex_entry_key ON codex_entry(ifnull(fid,''), system_address, body_id, entry_id);

    CREATE TABLE codex_trait (
        system_address INTEGER NOT NULL, body_id INTEGER NOT NULL, entry_id INTEGER NOT NULL, trait TEXT NOT NULL,
        PRIMARY KEY(system_address, body_id, entry_id, trait),
        FOREIGN KEY(system_address, body_id) REFERENCES body ON DELETE CASCADE
    ) STRICT, WITHOUT ROWID;

    CREATE TABLE carrier (
        id INTEGER PRIMARY KEY,
        callsign TEXT NOT NULL,
        name TEXT,
        type TEXT NOT NULL CHECK(type IN ('fleet','squadron')),
        updated_at TEXT NOT NULL
    ) STRICT;

    -- The carrier ID can reference a personal or foreign carrier.
    CREATE TABLE visit (
        fid TEXT NOT NULL REFERENCES commander(fid),
        -- Galaxy may process the same arrival after the commander.
        system_address INTEGER NOT NULL REFERENCES system(address) DEFERRABLE INITIALLY DEFERRED,
        at TEXT NOT NULL,
        transport TEXT NOT NULL CHECK(transport IN ('ship','taxi','carrier','unknown')),
        carrier_id INTEGER,
        PRIMARY KEY(fid, at, system_address)
    ) STRICT, WITHOUT ROWID;
    CREATE INDEX visit_system ON visit(fid, system_address, at);

    CREATE TABLE game_session (
        id TEXT PRIMARY KEY, fid TEXT NOT NULL REFERENCES commander(fid), started_at TEXT NOT NULL, ended_at TEXT,
        interrupted INTEGER NOT NULL DEFAULT 0, mode TEXT, private_group TEXT, game_version TEXT, build TEXT,
        start_credits INTEGER, end_credits INTEGER
    ) STRICT;
    CREATE INDEX open_session ON game_session(fid) WHERE ended_at IS NULL;
    CREATE INDEX sessions_by_commander ON game_session(fid, started_at);

    CREATE TABLE credit_transaction (
        session_id TEXT NOT NULL REFERENCES game_session(id), journal_file TEXT NOT NULL, journal_offset INTEGER NOT NULL,
        part INTEGER NOT NULL, at TEXT NOT NULL, system_address INTEGER, station_id INTEGER, station_name TEXT,
        event TEXT NOT NULL, activity TEXT NOT NULL, amount INTEGER NOT NULL, description TEXT, quantity INTEGER,
        internal INTEGER NOT NULL, inferred INTEGER NOT NULL,
        PRIMARY KEY(journal_file, journal_offset, part)
    ) STRICT, WITHOUT ROWID;
    CREATE INDEX payments_by_session ON credit_transaction(session_id,at);

    CREATE VIEW current_commander AS
        SELECT c.*, g.name AS system_name, session.started_at, session.ended_at,
            session.ended_at IS NULL AND session.id IS NOT NULL AS active
        FROM commander c
        LEFT JOIN system g ON g.address=c.system_address
        LEFT JOIN game_session session ON session.id=c.session_id
        ORDER BY active DESC, session.started_at DESC, c.updated_at DESC LIMIT 1;

    CREATE TABLE commander_rank (
        fid TEXT REFERENCES commander(fid), discipline TEXT, rank INTEGER, progress INTEGER, PRIMARY KEY(fid,discipline)
    ) STRICT;
    CREATE TABLE commander_reputation (
        fid TEXT REFERENCES commander(fid), faction TEXT, reputation REAL, PRIMARY KEY(fid,faction)
    ) STRICT;
    CREATE TABLE commander_statistic (
        fid TEXT REFERENCES commander(fid), category TEXT, statistic TEXT, value ANY NOT NULL, PRIMARY KEY(fid,category,statistic)
    ) STRICT;
    CREATE TABLE commander_engineer (
        fid TEXT REFERENCES commander(fid), name TEXT, engineer_id INTEGER, progress TEXT, rank INTEGER, rank_progress INTEGER, PRIMARY KEY(fid,name)
    ) STRICT;
    CREATE TABLE commander_crew (
        fid TEXT REFERENCES commander(fid), crew_id INTEGER, name TEXT, role TEXT, faction TEXT, rank INTEGER, PRIMARY KEY(fid,crew_id)
    ) STRICT;
    CREATE TABLE commander_material (
        fid TEXT REFERENCES commander(fid), category TEXT, name TEXT, quantity INTEGER, PRIMARY KEY(fid,category,name)
    ) STRICT;
    CREATE TABLE commander_inventory (
        fid TEXT REFERENCES commander(fid), container TEXT, category TEXT, name TEXT, owner_id INTEGER, mission_id INTEGER, quantity INTEGER,
        PRIMARY KEY(fid,container,category,name,owner_id,mission_id)
    ) STRICT;
    CREATE TABLE commander_mission (
        fid TEXT REFERENCES commander(fid), mission_id INTEGER, name TEXT, status TEXT, faction TEXT, destination TEXT, station TEXT,
        expiry TEXT, reward INTEGER, commodity TEXT, quantity INTEGER, passenger INTEGER, PRIMARY KEY(fid,mission_id)
    ) STRICT;
    CREATE TABLE commander_equipment (
        fid TEXT REFERENCES commander(fid), id INTEGER, type TEXT, name TEXT, grade INTEGER, PRIMARY KEY(fid,id)
    ) STRICT;
    CREATE TABLE equipment_mod (
        fid TEXT REFERENCES commander(fid), id INTEGER, name TEXT, PRIMARY KEY(fid,id,name)
    ) STRICT;
    CREATE TABLE suit_loadout (
        fid TEXT REFERENCES commander(fid), id INTEGER, name TEXT, suit_id INTEGER, PRIMARY KEY(fid,id)
    ) STRICT;
    CREATE TABLE suit_weapon (
        fid TEXT REFERENCES commander(fid), loadout_id INTEGER, slot TEXT, weapon_id INTEGER, PRIMARY KEY(fid,loadout_id,slot)
    ) STRICT;
    CREATE TABLE depot_payment (
        fid TEXT REFERENCES commander(fid), market_id INTEGER, commodity TEXT, price INTEGER, PRIMARY KEY(fid,market_id,commodity)
    ) STRICT;

    CREATE TABLE commander_carrier (
        id INTEGER PRIMARY KEY,
        fid TEXT NOT NULL UNIQUE REFERENCES commander(fid),
        callsign TEXT, name TEXT,
        purchased_at TEXT, purchase_price INTEGER,
        variant TEXT, bought_at_market INTEGER, docking_access TEXT, allow_notorious INTEGER, fuel INTEGER, current_range REAL, max_range REAL,
        pending_decommission INTEGER, scrap_time TEXT, balance INTEGER, reserve_balance INTEGER, available_balance INTEGER, reserve_percent REAL,
        capacity INTEGER, free_space INTEGER, services_space INTEGER, cargo INTEGER, reserved INTEGER, ship_space INTEGER, module_space INTEGER,
        system_address INTEGER, system_name TEXT, body_id INTEGER, body_name TEXT, jump_address INTEGER, jump_system TEXT, jump_body_id INTEGER,
        jump_body TEXT, departure_time TEXT, updated_at TEXT NOT NULL
    ) STRICT;
    CREATE TABLE carrier_tariff (
        fid TEXT REFERENCES commander(fid), service TEXT, rate REAL, PRIMARY KEY(fid,service)
    ) STRICT;
    CREATE TABLE carrier_service (
        fid TEXT REFERENCES commander(fid), role TEXT, active INTEGER, enabled INTEGER, crew_name TEXT, PRIMARY KEY(fid,role)
    ) STRICT;
    CREATE TABLE carrier_pack (
        fid TEXT REFERENCES commander(fid), type TEXT, theme TEXT, tier INTEGER, PRIMARY KEY(fid,type,theme,tier)
    ) STRICT;
    CREATE TABLE carrier_order (
        fid TEXT REFERENCES commander(fid), commodity TEXT, black_market INTEGER, direction TEXT, quantity INTEGER, price INTEGER,
        PRIMARY KEY(fid,commodity,black_market)
    ) STRICT;
    CREATE TABLE carrier_cargo (
        fid TEXT REFERENCES commander(fid), commodity TEXT, quantity INTEGER, PRIMARY KEY(fid,commodity)
    ) STRICT;
    CREATE TABLE carrier_visit (
        carrier_id INTEGER NOT NULL, at TEXT NOT NULL, system_address INTEGER NOT NULL, system_name TEXT, body_id INTEGER, body_name TEXT,
        PRIMARY KEY(carrier_id,at,system_address)
    ) STRICT, WITHOUT ROWID;

    CREATE TABLE ship (
        fid TEXT REFERENCES commander(fid), id INTEGER, type TEXT, name TEXT, ident TEXT, hot INTEGER, value INTEGER,
        hull_value INTEGER, modules_value INTEGER, rebuy INTEGER, hull_health REAL, repaired_points REAL, unladen_mass REAL, max_jump_range REAL,
        fuel REAL, fuel_reserve REAL, fuel_capacity REAL, reserve_capacity REAL, cargo_capacity INTEGER, cargo_count INTEGER,
        system_address INTEGER, system_name TEXT, market_id INTEGER, station_name TEXT, in_transit INTEGER, arrival_time TEXT,
        transfer_price INTEGER, transfer_seconds INTEGER, updated_at TEXT, PRIMARY KEY(fid,id)
    ) STRICT;
    CREATE TABLE ship_module (
        fid TEXT, ship_id INTEGER, slot TEXT, item TEXT, enabled INTEGER, priority INTEGER, health REAL, value INTEGER, hot INTEGER,
        ammo_clip INTEGER, ammo_hopper INTEGER, engineer TEXT, engineer_id INTEGER, blueprint TEXT, blueprint_id INTEGER,
        level INTEGER, quality REAL, experimental TEXT, PRIMARY KEY(fid,ship_id,slot),
        FOREIGN KEY(fid,ship_id) REFERENCES ship DEFERRABLE INITIALLY DEFERRED
    ) STRICT;
    CREATE TABLE ship_modifier (
        fid TEXT, ship_id INTEGER, slot TEXT, label TEXT, value ANY, original_value REAL, less_is_good INTEGER,
        PRIMARY KEY(fid,ship_id,slot,label), FOREIGN KEY(fid,ship_id,slot) REFERENCES ship_module DEFERRABLE INITIALLY DEFERRED
    ) STRICT;
    CREATE TABLE ship_cargo (
        fid TEXT, ship_id INTEGER, commodity TEXT, mission_id INTEGER, quantity INTEGER, stolen INTEGER,
        PRIMARY KEY(fid,ship_id,commodity,mission_id), FOREIGN KEY(fid,ship_id) REFERENCES ship DEFERRABLE INITIALLY DEFERRED
    ) STRICT;
    CREATE TABLE stored_module (
        fid TEXT REFERENCES commander(fid), slot INTEGER, item TEXT, market_id INTEGER, system_name TEXT, in_transit INTEGER,
        transfer_cost INTEGER, transfer_seconds INTEGER, buy_price INTEGER, hot INTEGER, blueprint TEXT, level INTEGER, quality REAL,
        experimental TEXT, PRIMARY KEY(fid,slot)
    ) STRICT;
` ];
