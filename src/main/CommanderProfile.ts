// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import { id } from "./ids.ts";
import { type Event, type TableFactory, fields, flag, items, num, text } from "./state.ts";

export const profileEvents = [
    "Rank", "Progress", "Promotion", "Reputation", "Statistics", "EngineerProgress", "CrewHire", "CrewFire", "CrewAssign", "NpcCrewRank",
    "Missions", "MissionAccepted", "MissionRedirected", "MissionFailed", "MissionCompleted", "MissionAbandoned"
];

/** Commander progression, statistics, missions and hired crew. */
export class CommanderProfile {
    public readonly ranks;
    public readonly reputation;
    public readonly statistics;
    public readonly engineers;
    public readonly crew;
    public readonly missions;

    public constructor(table: TableFactory) {
        this.ranks = table("commander_rank", "discipline");
        this.reputation = table("commander_reputation", "faction");
        this.statistics = table("commander_statistic", "category", "statistic");
        this.engineers = table("commander_engineer", "name");
        this.crew = table("commander_crew", "crew_id");
        this.missions = table("commander_mission", "mission_id");
    }

    public update(fid: string, data: Event): void {
        switch (data.event) {
            case "Rank": case "Progress": case "Promotion": case "Reputation":
                for (const [ key, value ] of Object.entries(data)) {
                    if (typeof value !== "number") {
                        continue;
                    }
                    if (data.event === "Reputation") {
                        this.reputation.put(fid, { faction: key, reputation: value });
                    } else {
                        const row = this.ranks.edit(fid, key);
                        row[data.event === "Progress" ? "progress" : "rank"] = value;
                        if (data.event === "Promotion") {
                            row.progress = 0;
                        }
                    }
                }
                break;
            case "Statistics":
                this.statistics.clear(fid);
                for (const [ category, group ] of Object.entries(data)) {
                    for (const [ statistic, value ] of Object.entries(fields(group))) {
                        if (typeof value === "number" || typeof value === "string" || typeof value === "bigint") {
                            this.statistics.put(fid, { category, statistic, value });
                        }
                    }
                }
                break;
            case "EngineerProgress":
                for (const engineer of items(data.Engineers)) {
                    this.engineers.put(fid, { name: text(engineer.Engineer), engineer_id: id(engineer.EngineerID),
                        progress: text(engineer.Progress), rank: num(engineer.Rank), rank_progress: num(engineer.RankProgress) });
                }
                break;
            case "CrewFire":
                this.crew.remove(fid, id(data.CrewID));
                break;
            case "CrewHire": case "CrewAssign": case "NpcCrewRank": {
                const key = id(data.CrewID ?? data.NpcCrewId);
                if (key != null) {
                    const row = this.crew.edit(fid, key);
                    row.name = text(data.Name ?? data.NpcCrewName);
                    row.role = text(data.Role) ?? row.role ?? null;
                    row.faction = text(data.Faction) ?? row.faction ?? null;
                    row.rank = num(data.CombatRank ?? data.RankCombat) ?? row.rank ?? null;
                }
                break;
            }
            case "Missions": {
                const seen = new Set();
                for (const status of [ "Active", "Failed", "Complete" ]) {
                    for (const mission of items(data[status])) {
                        const key = id(mission.MissionID);
                        if (key != null) {
                            seen.add(key);
                            const row = this.missions.edit(fid, key);
                            row.name = text(mission.LocalisedName ?? mission.Name);
                            row.status = status;
                            row.passenger = flag(mission.PassengerMission);
                        }
                    }
                }
                this.missions.clear(fid, row => !seen.has(row.mission_id));
                break;
            }
            case "MissionAccepted": case "MissionRedirected": {
                const key = id(data.MissionID);
                if (key != null) {
                    const row = this.missions.edit(fid, key);
                    row.name = text(data.LocalisedName ?? data.Name);
                    row.status = "Active";
                    row.destination = text(data.NewDestinationSystem ?? data.DestinationSystem);
                    row.station = text(data.NewDestinationStation ?? data.DestinationStation);
                    if (data.event === "MissionAccepted") {
                        Object.assign(row, { faction: text(data.Faction), expiry: text(data.Expiry), reward: num(data.Reward),
                            commodity: text(data.Commodity), quantity: num(data.Count), passenger: flag(data.PassengerMission) });
                    }
                }
                break;
            }
            default:
                this.missions.remove(fid, id(data.MissionID));
        }
    }
}
