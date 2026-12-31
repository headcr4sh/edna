CREATE TABLE system (address INTEGER PRIMARY KEY, name TEXT COLLATE NOCASE, x REAL, y REAL, z REAL, cell INTEGER, star_class TEXT);
CREATE TABLE sector (id INTEGER PRIMARY KEY, name TEXT NOT NULL COLLATE NOCASE);
CREATE TABLE commander (id INTEGER PRIMARY KEY, fid TEXT NOT NULL UNIQUE, name TEXT);
CREATE TABLE visit (commander_id INTEGER NOT NULL REFERENCES commander(id), system_address INTEGER NOT NULL REFERENCES system(address), at INTEGER NOT NULL, PRIMARY KEY (commander_id, system_address, at)) WITHOUT ROWID;
CREATE TABLE journal_read (id INTEGER PRIMARY KEY, file TEXT NOT NULL, offset INTEGER NOT NULL, commander_id INTEGER REFERENCES commander(id), last_system_address INTEGER, scan_system_address INTEGER, telepresence INTEGER NOT NULL DEFAULT 0, res_drop TEXT, importer_version INTEGER NOT NULL DEFAULT 0, full_read_started INTEGER, full_read_at INTEGER, station_drop TEXT);
CREATE TABLE edsm_catalogue (id INTEGER PRIMARY KEY, systems INTEGER NOT NULL, dump_of TEXT NOT NULL);
CREATE TABLE body (
      system_address INTEGER NOT NULL,
      body_id INTEGER NOT NULL, kind INTEGER NOT NULL, name TEXT,
      parent_id INTEGER, parent_kind INTEGER, last_scan_type TEXT,
      distance_ls REAL, radius REAL, surface_temperature REAL, rotation_period REAL, axial_tilt REAL, semi_major_axis REAL, eccentricity REAL, orbital_inclination REAL, periapsis REAL, orbital_period REAL, ascending_node REAL, stellar_mass REAL, absolute_magnitude REAL, mass_em REAL, surface_gravity REAL, surface_pressure REAL,
      subclass INTEGER, age_my INTEGER, tidal_lock INTEGER, landable INTEGER,
      star_type TEXT, luminosity TEXT, planet_class TEXT, terraform_state TEXT, atmosphere TEXT, atmosphere_type TEXT, volcanism TEXT, reserve_level TEXT, rings TEXT, materials TEXT, composition TEXT, atmosphere_composition TEXT,
      mean_anomaly REAL, anomaly_epoch INTEGER, updated_at INTEGER NOT NULL,
      PRIMARY KEY (system_address, body_id)
    ) WITHOUT ROWID
  ;
CREATE TABLE commander_system (
        commander_id INTEGER NOT NULL REFERENCES commander(id),
        system_address INTEGER NOT NULL,
        honked INTEGER NOT NULL DEFAULT 0, honked_at INTEGER,
        body_count INTEGER, progress REAL,
        all_found INTEGER NOT NULL DEFAULT 0, all_found_at INTEGER, found_count INTEGER,
        discovery_bodies INTEGER, beacon_bodies INTEGER,
        PRIMARY KEY (commander_id, system_address)
      ) WITHOUT ROWID
    ;
CREATE TABLE commander_body (
        commander_id INTEGER NOT NULL REFERENCES commander(id),
        system_address INTEGER NOT NULL, body_id INTEGER NOT NULL,
        scanned INTEGER NOT NULL DEFAULT 0, scan_type TEXT,
        first_scanned_at INTEGER, last_scanned_at INTEGER,
        detailed INTEGER NOT NULL DEFAULT 0, mapped INTEGER NOT NULL DEFAULT 0,
        mapped_at INTEGER, probes_used INTEGER, efficiency_target INTEGER,
        was_discovered INTEGER, was_mapped INTEGER, was_footfalled INTEGER,
        PRIMARY KEY (commander_id, system_address, body_id),
        FOREIGN KEY (system_address, body_id) REFERENCES body(system_address, body_id)
      ) WITHOUT ROWID
    ;
CREATE TABLE body_signal (
        system_address INTEGER NOT NULL, body_id INTEGER NOT NULL,
        type TEXT NOT NULL COLLATE NOCASE, name TEXT, count INTEGER NOT NULL,
        dss INTEGER NOT NULL,
        PRIMARY KEY (system_address, body_id, type),
        FOREIGN KEY (system_address, body_id) REFERENCES body(system_address, body_id)
      ) WITHOUT ROWID
    ;
CREATE TABLE body_organism (
        id INTEGER PRIMARY KEY,
        system_address INTEGER NOT NULL, body_id INTEGER NOT NULL,
        symbol TEXT NOT NULL COLLATE NOCASE,
        genus TEXT, genus_name TEXT, species TEXT, species_name TEXT,
        variant TEXT, variant_name TEXT, entry_id INTEGER,
        UNIQUE (system_address, body_id, symbol),
        FOREIGN KEY (system_address, body_id) REFERENCES body(system_address, body_id)
      );
CREATE TABLE commander_organism (
        commander_id INTEGER NOT NULL REFERENCES commander(id),
        organism_id INTEGER NOT NULL REFERENCES body_organism(id),
        codex_scanned INTEGER NOT NULL DEFAULT 0, codex_at INTEGER, was_logged INTEGER,
        samples INTEGER NOT NULL DEFAULT 0, sampled_at INTEGER, analysed_at INTEGER,
        PRIMARY KEY (commander_id, organism_id)
      ) WITHOUT ROWID
    ;
CREATE INDEX system_name ON system (name) WHERE name IS NOT NULL;
CREATE INDEX sector_name ON sector (name);
CREATE INDEX system_cell ON system (cell) WHERE cell IS NOT NULL;
CREATE INDEX visit_commander_time ON visit (commander_id, at DESC, system_address DESC);
CREATE TABLE galaxy_fleet (commander_id INTEGER PRIMARY KEY REFERENCES commander(id), snapshot TEXT NOT NULL);
CREATE TABLE spansh_catalogue (id INTEGER PRIMARY KEY, systems INTEGER NOT NULL, dump_of TEXT NOT NULL, checked_at TEXT NOT NULL);
CREATE TABLE spansh_resume (id INTEGER PRIMARY KEY, path TEXT NOT NULL, modified TEXT NOT NULL, etag TEXT, total INTEGER NOT NULL, processed INTEGER NOT NULL, added INTEGER NOT NULL, offset INTEGER NOT NULL, bits INTEGER NOT NULL, value INTEGER NOT NULL, crc INTEGER NOT NULL, length INTEGER NOT NULL, dictionary BLOB NOT NULL);
CREATE TABLE res (
      system_address INTEGER NOT NULL,
      kind TEXT NOT NULL,
      ring TEXT NOT NULL,
      seen INTEGER NOT NULL,
      PRIMARY KEY (system_address, kind, ring)
    ) WITHOUT ROWID
  ;
CREATE TABLE fleet_carrier (commander_id INTEGER PRIMARY KEY REFERENCES commander(id), journal TEXT NOT NULL);
CREATE TABLE fleet_carrier_move (commander_id INTEGER NOT NULL REFERENCES commander(id), sequence INTEGER NOT NULL, market INTEGER NOT NULL, at INTEGER NOT NULL, symbol TEXT NOT NULL, tons INTEGER NOT NULL, space_tons INTEGER, PRIMARY KEY(commander_id, sequence)) WITHOUT ROWID;
CREATE INDEX fleet_carrier_move_market ON fleet_carrier_move (commander_id, market, at);
CREATE TABLE fleet_carrier_frontier (commander_id INTEGER PRIMARY KEY REFERENCES commander(id), market INTEGER NOT NULL, at INTEGER NOT NULL, snapshot TEXT NOT NULL);
CREATE TABLE fleet_carrier_history (id INTEGER PRIMARY KEY, commander_id INTEGER NOT NULL REFERENCES commander(id), market INTEGER NOT NULL, at INTEGER NOT NULL, kind TEXT NOT NULL, action TEXT, subject TEXT, detail TEXT, amount INTEGER);
CREATE INDEX fleet_carrier_history_date ON fleet_carrier_history (commander_id, market, at DESC, id DESC);
CREATE TABLE fleet_carrier_order (id INTEGER PRIMARY KEY, commander_id INTEGER NOT NULL REFERENCES commander(id), market INTEGER NOT NULL, at INTEGER NOT NULL, change TEXT NOT NULL);
CREATE INDEX fleet_carrier_order_market ON fleet_carrier_order (commander_id, market, id);
CREATE TABLE fleet_carrier_observation (market INTEGER NOT NULL, at INTEGER NOT NULL, board TEXT NOT NULL, change TEXT NOT NULL, PRIMARY KEY(market, at, board)) WITHOUT ROWID;
CREATE TABLE frontier_visit (commander_id INTEGER NOT NULL REFERENCES commander(id), system_address INTEGER NOT NULL, PRIMARY KEY (commander_id, system_address)) WITHOUT ROWID;
CREATE TABLE frontier_visit_import (commander_id INTEGER PRIMARY KEY REFERENCES commander(id), at INTEGER NOT NULL, systems INTEGER NOT NULL, new_systems INTEGER NOT NULL);
CREATE TABLE station (system_address INTEGER NOT NULL, name TEXT NOT NULL COLLATE NOCASE, surface INTEGER, market_id INTEGER NOT NULL, station_type TEXT, station_body_id INTEGER, parent_body_id INTEGER, parent_name TEXT, parent_source TEXT, latitude REAL, longitude REAL, distance_ls REAL, economy TEXT, economy_label TEXT, economies TEXT, services TEXT, pads_small INTEGER, pads_medium INTEGER, pads_large INTEGER, first_seen TEXT, last_seen TEXT, CHECK(typeof(market_id)='integer' AND market_id>0), PRIMARY KEY(market_id)) WITHOUT ROWID;
CREATE INDEX station_name ON station(system_address, name);
CREATE TABLE station_edit (market_id INTEGER PRIMARY KEY, edited_at INTEGER NOT NULL, name TEXT);
CREATE TABLE system_details (
      system_address INTEGER PRIMARY KEY, reserve_level TEXT NOT NULL
    );
CREATE TABLE colony(
    system_address INTEGER PRIMARY KEY,
    commander_id INTEGER NOT NULL REFERENCES commander(id));
CREATE TABLE galaxy_colonisation (commander_id INTEGER PRIMARY KEY REFERENCES commander(id), snapshot TEXT NOT NULL);
CREATE TABLE construction_site(
      commander_id INTEGER NOT NULL REFERENCES commander(id),
      market_id INTEGER NOT NULL, priority INTEGER NOT NULL,
      system_address INTEGER, name TEXT, completed INTEGER NOT NULL,
      primary_ship INTEGER NOT NULL, planned_type TEXT, subtype TEXT, layout TEXT,
      parent_id INTEGER, depot TEXT NOT NULL,
      PRIMARY KEY(commander_id, market_id)) WITHOUT ROWID;
CREATE TABLE station_details(
      market_id INTEGER PRIMARY KEY, system_address INTEGER NOT NULL,
      planned_type TEXT, subtype TEXT, layout TEXT,
      primary_port INTEGER NOT NULL DEFAULT 0,
      link_receiver INTEGER NOT NULL DEFAULT 0);
CREATE UNIQUE INDEX one_primary_port ON station_details(system_address) WHERE primary_port=1;
CREATE TABLE colony_slots(
      commander_id INTEGER NOT NULL REFERENCES commander(id),
      system_address INTEGER NOT NULL, body_id INTEGER NOT NULL,
      orbit INTEGER NOT NULL, surface INTEGER NOT NULL,
      PRIMARY KEY(commander_id, system_address, body_id)) WITHOUT ROWID;
CREATE TABLE planned_facility(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      commander_id INTEGER NOT NULL REFERENCES commander(id),
      system_address INTEGER NOT NULL, parent_id INTEGER NOT NULL,
      name TEXT COLLATE NOCASE NOT NULL, type TEXT NOT NULL, subtype TEXT, layout TEXT,
      paused INTEGER NOT NULL DEFAULT 0, primary_port INTEGER NOT NULL DEFAULT 0,
      UNIQUE(system_address, commander_id, name));
CREATE TABLE planned_demolition(
      commander_id INTEGER NOT NULL REFERENCES commander(id),
      system_address INTEGER NOT NULL, market_id INTEGER NOT NULL,
      PRIMARY KEY(commander_id, system_address, market_id)) WITHOUT ROWID;
CREATE TABLE colony_blueprint(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      commander_id INTEGER NOT NULL REFERENCES commander(id),
      system_address INTEGER NOT NULL, name TEXT NOT NULL COLLATE NOCASE,
      created_at TEXT NOT NULL, updated_at TEXT NOT NULL,
      data TEXT NOT NULL, baseline TEXT,
      UNIQUE(commander_id, system_address, name));
CREATE UNIQUE INDEX active_blueprint
      ON colony_blueprint(commander_id,system_address) WHERE baseline IS NOT NULL;
CREATE TABLE carrier_name (callsign TEXT PRIMARY KEY, name TEXT NOT NULL, observed_at INTEGER NOT NULL) WITHOUT ROWID;
CREATE TABLE game_state (commander_id INTEGER NOT NULL REFERENCES commander(id), block TEXT NOT NULL, json BLOB NOT NULL, at INTEGER NOT NULL, revision INTEGER NOT NULL DEFAULT 1, PRIMARY KEY (commander_id, block));
CREATE TABLE kept_state (owner TEXT NOT NULL, key TEXT NOT NULL, json BLOB NOT NULL, PRIMARY KEY (owner, key)) WITHOUT ROWID;
