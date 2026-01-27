/* eslint-disable */
/**
 * Generated `api` utility.
 *
 * THIS CODE IS AUTOMATICALLY GENERATED.
 *
 * To regenerate, run `npx convex dev`.
 * @module
 */

import type * as crons from "../crons.js";
import type * as http from "../http.js";
import type * as src_agentEvents from "../src/agentEvents.js";
import type * as src_connect from "../src/connect.js";
import type * as src_debug from "../src/debug.js";
import type * as src_dispatcher from "../src/dispatcher.js";
import type * as src_healthIngestion from "../src/healthIngestion.js";
import type * as src_magicMoment from "../src/magicMoment.js";
import type * as src_messaging from "../src/messaging.js";
import type * as src_metrics from "../src/metrics.js";
import type * as src_profiles from "../src/profiles.js";
import type * as src_whoopInternal from "../src/whoopInternal.js";
import type * as src_whoopWebhook from "../src/whoopWebhook.js";

import type {
  ApiFromModules,
  FilterApi,
  FunctionReference,
} from "convex/server";

declare const fullApi: ApiFromModules<{
  crons: typeof crons;
  http: typeof http;
  "src/agentEvents": typeof src_agentEvents;
  "src/connect": typeof src_connect;
  "src/debug": typeof src_debug;
  "src/dispatcher": typeof src_dispatcher;
  "src/healthIngestion": typeof src_healthIngestion;
  "src/magicMoment": typeof src_magicMoment;
  "src/messaging": typeof src_messaging;
  "src/metrics": typeof src_metrics;
  "src/profiles": typeof src_profiles;
  "src/whoopInternal": typeof src_whoopInternal;
  "src/whoopWebhook": typeof src_whoopWebhook;
}>;

/**
 * A utility for referencing Convex functions in your app's public API.
 *
 * Usage:
 * ```js
 * const myFunctionReference = api.myModule.myFunction;
 * ```
 */
export declare const api: FilterApi<
  typeof fullApi,
  FunctionReference<any, "public">
>;

/**
 * A utility for referencing Convex functions in your app's internal API.
 *
 * Usage:
 * ```js
 * const myFunctionReference = internal.myModule.myFunction;
 * ```
 */
export declare const internal: FilterApi<
  typeof fullApi,
  FunctionReference<any, "internal">
>;

export declare const components: {};
