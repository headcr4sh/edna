// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import { ComponentContext, For, If, type JSX, type NoProps, component, render } from "@kayahr/harmless";
import { batch, createEffect, createSignal } from "@kayahr/signal";

import { type SessionPage, pageSize } from "../common/protocol.ts";
import { Commander } from "./Commander.ts";
import { Connection } from "./Connection.ts";
import { FleetCarrier, Ships } from "./fleet.ts";
import { GameSessions } from "./GameSessions.ts";
import { shipTypeName } from "./shipNames.ts";

const number = new Intl.NumberFormat("en-US");
const date = new Intl.DateTimeFormat("en-GB", { day: "2-digit", month: "short", year: "numeric", timeZone: "UTC" });
const formatAmount = (value: number | null): string => value == null ? "—" : number.format(value);
const time = (utc: string): string => utc.slice(11, 19);

function Identity(_props: NoProps, commander: Commander): JSX.Element {
    return <div class="identity">
        <h1>{() => commander.name() ?? "No commander"}</h1>
        <If test={() => commander.name() != null} else={<p class="empty">Waiting for the first Commander journal entry.</p>}>
            <span class="activity" data-active={() => String(commander.active())}>
                <span class="dot"/>{() => commander.active() ? "Active" : "Inactive"}
            </span>
        </If>
    </div>;
}
component(Identity, [ Commander ]);

function Balance(_props: NoProps, commander: Commander): JSX.Element {
    return <div class="balance">
        <div class="label">
            <svg viewBox="0 0 24 24" aria-hidden="true">
                <ellipse cx="9" cy="5" rx="7" ry="3"/>
                <path d="M2 5v10c0 2 3 3 7 3M2 10c0 2 3 3 7 3M16 5v4"/>
                <circle cx="16" cy="16" r="6"/><path d="M14 16h4m-2-2v4"/>
            </svg>
            Credit balance
        </div>
        <p aria-live="polite"><span>{() => formatAmount(commander.credits())}</span> <small>CR</small></p>
    </div>;
}
component(Balance, [ Commander ]);

function ShipPanel(_props: NoProps, ships: Ships): JSX.Element {
    return <section class="panel asset" aria-label="Current ship">
        <h2 class="label">
            <svg viewBox="0 0 24 24" aria-hidden="true">
                <path d="M2 16 10 7h4l8 9v2H2Zm4 2 8-11m4 11L10 7"/>
            </svg>
            Current ship
        </h2>
        <If test={() => ships.id() != null} else={<p class="empty">No ship recorded</p>}>
            <h3>{() => ships.name() ?? shipTypeName(ships.type()) ?? "Unnamed ship"} <small>{ships.ident}</small></h3>
            <dl>
                <div><dt>Hull</dt><dd>{() => {
                    const hull = ships.hullHealth();
                    return hull == null ? "—" : `${Math.round(hull * 100)}%`;
                }}</dd></div>
                <div><dt>Fuel</dt><dd>{() => {
                    const fuel = ships.fuel();
                    return `${fuel == null ? "—" : number.format(Math.round(fuel * 10) / 10)} / ${formatAmount(ships.fuelCapacity())}`;
                }}</dd></div>
                <div>
                    <dt>{() => ships.cargo() == null ? "Cargo capacity" : "Cargo"}</dt>
                    <dd>{() => ships.cargo() == null ? formatAmount(ships.cargoCapacity())
                        : `${formatAmount(ships.cargo())} / ${formatAmount(ships.cargoCapacity())}`}</dd>
                </div>
            </dl>
        </If>
    </section>;
}
component(ShipPanel, [ Ships ]);

function CarrierPanel(_props: NoProps, carrier: FleetCarrier): JSX.Element {
    return <section class="panel asset" aria-label="Fleet carrier">
        <h2 class="label">
            <svg viewBox="0 0 24 24" aria-hidden="true">
                <path d="M9 3h6l7 14-3 4h-3l-1-2H9l-1 2H5l-3-4Z"/>
                <circle cx="12" cy="12" r="4"/><path d="M9.5 12h5"/>
            </svg>
            Fleet carrier
        </h2>
        <If test={() => carrier.id() != null} else={<p class="empty">No fleet carrier recorded</p>}>
            <h3>{() => carrier.name() ?? "Unnamed carrier"} <small>{carrier.callsign}</small></h3>
            <dl>
                <div><dt>Balance</dt><dd>{() => formatAmount(carrier.balance())} <small>CR</small></dd></div>
                <div><dt>Free space</dt><dd>{() => formatAmount(carrier.freeSpace())}</dd></div>
                <div><dt>Tritium</dt><dd>{() => formatAmount(carrier.fuel())}</dd></div>
            </dl>
        </If>
    </section>;
}
component(CarrierPanel, [ FleetCarrier ]);

function Profile(_props: NoProps, connection: Connection): JSX.Element {
    return <section class="profile panel" aria-label="Commander overview">
        <div class="orbit" aria-hidden="true"/>
        <div class="profile-content">
            <div class="label">
                <svg viewBox="0 0 24 24" aria-hidden="true">
                    <path d="M19 6A9 9 0 0 0 3 12l3 8 14 1 1-3-7-2-2-6 7-4ZM13 11l7-3 1 3-.8 4-5.2-1Z"/>
                    <circle cx="8" cy="12" r="1.5"/>
                </svg>
                Commander
            </div>
            <Identity/>
            <Balance/>
            <If test={() => connection.status() !== "connected"}>
                <output class="notice">{() => connection.status() === "reconnecting"
                    ? "Connection lost. Reconnecting…" : "Connecting…"}</output>
            </If>
        </div>
    </section>;
}
component(Profile, [ Connection ]);

function Sessions(_props: NoProps, sessions: GameSessions, context: ComponentContext): JSX.Element {
    const [ page, setPage ] = createSignal<SessionPage | null>(null);
    const [ offset, setOffset ] = createSignal(0);
    const [ error, setError ] = createSignal(false);
    const [ loading, setLoading ] = createSignal(true);
    const controller = new AbortController();
    context.onDispose(() => controller.abort());

    async function load(start: number): Promise<void> {
        setLoading(true);
        setError(false);
        try {
            const result = await sessions.getPage(start, controller.signal);
            if (!controller.signal.aborted) {
                batch(() => {
                    setPage(result);
                    setOffset(start);
                });
            }
        } catch {
            if (!controller.signal.aborted) {
                setError(true);
            }
        } finally {
            if (!controller.signal.aborted) {
                setLoading(false);
            }
        }
    }

    void load(0);
    return <section class="sessions panel">
        <div class="session-header">
            <h1>Game sessions</h1>
            <span>{() => page()?.commander ?? ""}</span>
        </div>
        <If test={error}>
            <p role="alert">Could not load game sessions. <button on:click={() => void load(offset())}>Retry</button></p>
        </If>
        <If test={() => loading() && page() == null}><output>Loading sessions…</output></If>
        <If test={() => page()?.sessions.length === 0}><p>No recorded sessions yet.</p></If>
        <If test={() => (page()?.sessions.length ?? 0) > 0}>
            <div class="scroll">
                <table>
                    <thead><tr><th>Date</th><th>Start · UTC</th><th>End · UTC</th><th>Mode</th><th>Starting CR</th><th>Ending CR</th></tr></thead>
                    <tbody>
                        <For of={() => page()?.sessions}>{session => <tr>
                            <td>{() => date.format(new Date(session().startedAt))}</td>
                            <td>{() => time(session().startedAt)}</td>
                            <td>{() => {
                                const { endedAt, startedAt, interrupted } = session();
                                if (endedAt == null) {
                                    return "Active";
                                }
                                const nextDay = endedAt.slice(0, 10) !== startedAt.slice(0, 10);
                                return `${nextDay ? `${date.format(new Date(endedAt))} ` : ""}${time(endedAt)}${interrupted ? " *" : ""}`;
                            }}</td>
                            <td>{() => session().privateGroup ?? session().gameMode ?? "—"}</td>
                            <td>{() => formatAmount(session().startCredits)}</td>
                            <td>{() => formatAmount(session().endCredits)}</td>
                        </tr>}</For>
                    </tbody>
                </table>
            </div>
            <If test={() => page()?.sessions.some(row => row.interrupted) === true}>
                <p class="footnote">* No logout recorded. The next login marks the end of this session.</p>
            </If>
            <div class="pager">
                <button disabled={() => loading() || offset() === 0} on:click={() => void load(offset() - pageSize)}>← Newer</button>
                <span>{() => `${offset() + 1}–${offset() + (page()?.sessions.length ?? 0)}`}</span>
                <button disabled={() => loading() || !page()?.more} on:click={() => void load(offset() + pageSize)}>Older →</button>
            </div>
        </If>
    </section>;
}
component(Sessions, [ GameSessions, ComponentContext ]);

function Application(_props: NoProps, connection: Connection, context: ComponentContext): JSX.Element {
    const [ sessions, setSessions ] = createSignal(location.hash === "#sessions");
    const route = (): void => setSessions(location.hash === "#sessions");
    globalThis.addEventListener("hashchange", route);
    context.onDispose(() => globalThis.removeEventListener("hashchange", route));
    createEffect(() => { document.title = `${sessions() ? "Game sessions" : "Commander"} · E.D.N.A.`; });
    return <main>
        <header>
            <img src="/public/edna.svg" alt="" width={58} height={58}/>
            <div class="brand">E.D.N.A.</div>
            <span class="subtitle">Elite Dangerous<br/>Navigation Assistant</span>
        </header>
        <nav aria-label="Main">
            <a href="#commander" aria-current={() => sessions() ? undefined : "page"}>
                <svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="7" r="4"/><path d="M4 21v-2a7 6 0 0 1 7-6h2a7 6 0 0 1 7 6v2Z"/></svg>
                Commander
            </a>
            <a href="#sessions" aria-current={() => sessions() ? "page" : undefined}>
                <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M3 11a9 9 0 1 1 2 7M3 5v6h6m3-4v6l3 2"/></svg>
                Game sessions
            </a>
            <If test={() => !sessions()}>
                <span class="link" data-status={connection.status}>
                    <svg viewBox="0 0 20 18" aria-hidden="true"><path d="M2 17v-4m5 4V9m5 8V5m5 12V1"/></svg>
                    {() => connection.status() === "connected" ? "Connected" : "Connecting"}
                </span>
            </If>
        </nav>
        <If test={sessions} else={<>
            <Profile/>
            <div class="fleet"><ShipPanel/><CarrierPanel/></div>
        </>}><Sessions/></If>
    </main>;
}
component(Application, [ Connection, ComponentContext ]);

const root = document.getElementById("app")!;
const mount = (): void => {
    const app = render(<Application/>);
    root.replaceChildren(app);
    globalThis.addEventListener("pagehide", () => app[Symbol.dispose](), { once: true });
};
mount();
globalThis.addEventListener("pageshow", event => {
    if (event.persisted) {
        mount();
    }
});
