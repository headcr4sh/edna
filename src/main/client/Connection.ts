// SPDX-FileCopyrightText: 2026 Klaus Reimer <k@ailis.de>
// SPDX-License-Identifier: MIT

import { injector } from "@kayahr/di";
import type { Scope } from "@kayahr/scope";
import { batch, createSignal } from "@kayahr/signal";

import { LiveFields } from "../common/LiveFields.ts";
import { type Change, type Message, type Subscription, type Topic, type Topics, decode } from "../common/protocol.ts";

interface SubscriptionState {
    references: number;
    ready: Promise<unknown>;
    receive: (change: Change) => void;
}

function send(socket: WebSocket, type: Subscription["type"], topic: Topic): void {
    const message: Subscription = { type, topic };
    socket.send(JSON.stringify(message));
}

/** One socket per browser tab, one subscription per mounted service. */
export class Connection implements Disposable {
    readonly #status = createSignal<"idle" | "connecting" | "connected" | "reconnecting">("idle");
    readonly #subscriptions = new Map<Topic, SubscriptionState>();
    readonly #pending = new Set<Topic>();
    #socket?: WebSocket;
    #timer?: ReturnType<typeof setTimeout>;
    #retry = 500;

    /** Transport status, independent of the commander's in-game status. */
    public readonly status = this.#status[0];

    /** Retains the shared service until the requesting component is disposed. */
    public acquire<K extends Topic, T>(scope: Scope, topic: K, create: (fields: LiveFields<Topics[K]>) => T): Promise<T> {
        let subscription = this.#subscriptions.get(topic);
        if (subscription == null) {
            const { promise, resolve } = Promise.withResolvers<T>();
            let fields: LiveFields<Topics[K]> | undefined;
            subscription = {
                references: 0,
                ready: promise,
                receive: change => {
                    if (fields != null) {
                        fields.update(change.data as Partial<Topics[K]>);
                    } else if (change.type === "initial") {
                        fields = new LiveFields(change.data as Topics[K]);
                        resolve(create(fields));
                    }
                }
            };
            this.#subscriptions.set(topic, subscription);
            this.#pending.add(topic);
            if (this.#socket?.readyState === WebSocket.OPEN) {
                send(this.#socket, "subscribe", topic);
            } else if (this.#socket == null && this.#timer == null) {
                this.#status[1]("connecting");
                this.#connect();
            }
        }
        subscription.references++;
        scope.onDispose(() => {
            if (--subscription.references === 0) {
                this.#subscriptions.delete(topic);
                this.#pending.delete(topic);
                if (this.#socket?.readyState === WebSocket.OPEN) {
                    send(this.#socket, "unsubscribe", topic);
                }
                if (this.#subscriptions.size === 0) {
                    this.#disconnect();
                }
            }
        });
        return subscription.ready as Promise<T>;
    }

    #connect(): void {
        this.#timer = undefined;
        const url = new URL("/ws", location.href);
        url.protocol = location.protocol === "https:" ? "wss:" : "ws:";
        const socket = this.#socket = new WebSocket(url);
        socket.addEventListener("open", () => {
            if (this.#socket === socket) {
                for (const topic of this.#subscriptions.keys()) {
                    this.#pending.add(topic);
                    send(socket, "subscribe", topic);
                }
            }
        });
        socket.addEventListener("message", event => {
            if (this.#socket !== socket) {
                return;
            }
            const message = decode<Message>(String(event.data));
            batch(() => {
                for (const change of message.type === "batch" ? message.changes : [ message ]) {
                    this.#subscriptions.get(change.topic)?.receive(change);
                    if (change.type === "initial") {
                        this.#pending.delete(change.topic);
                    }
                }
                if (this.#pending.size === 0) {
                    this.#retry = 500;
                    this.#status[1]("connected");
                }
            });
        });
        socket.addEventListener("close", () => {
            if (this.#socket !== socket) {
                return;
            }
            this.#socket = undefined;
            this.#status[1]("reconnecting");
            this.#timer = setTimeout(() => this.#connect(), this.#retry);
            this.#retry = Math.min(15000, this.#retry * 2);
        });
    }

    #disconnect(): void {
        clearTimeout(this.#timer);
        this.#timer = undefined;
        const socket = this.#socket;
        this.#socket = undefined;
        this.#pending.clear();
        this.#retry = 500;
        socket?.close();
        this.#status[1]("idle");
    }

    /** @inheritdoc */
    public [Symbol.dispose](): void {
        this.#subscriptions.clear();
        this.#disconnect();
    }
}

injector.setClass(Connection);
