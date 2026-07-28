const MCP_PROTOCOL_VERSION = "2025-11-25";
const MCP_RESOURCE_URL =
  "https://hdqqfodlmiratsgohaft.supabase.co/functions/v1/scaler-mcp";
const RESOURCE_METADATA_URL =
  "https://scaler-auth-onboarding.vercel.app/.well-known/oauth-protected-resource";
const REQUIRED_OAUTH_SCOPE = "email";

type JsonRpcRequest = {
  jsonrpc: "2.0";
  id?: string | number | null;
  method: string;
  params?: Record<string, unknown>;
};

function jsonResponse(
  body: unknown,
  status = 200,
  extraHeaders: HeadersInit = {},
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      "cache-control": "no-store",
      "content-type": "application/json; charset=utf-8",
      ...extraHeaders,
    },
  });
}

function rpcError(
  id: JsonRpcRequest["id"],
  code: number,
  message: string,
): Response {
  return jsonResponse({
    jsonrpc: "2.0",
    id: id ?? null,
    error: { code, message },
  });
}

function originAllowed(request: Request): boolean {
  const origin = request.headers.get("origin");
  if (!origin) return true;
  const allowed = (Deno.env.get("SCALER_ALLOWED_ORIGINS") ?? "")
    .split(",")
    .map((value) => value.trim())
    .filter(Boolean);
  return allowed.includes(origin);
}

function bearerChallenge(
  error?: "invalid_token",
  description?: string,
): string {
  const parameters = [
    `resource_metadata="${RESOURCE_METADATA_URL}"`,
    `scope="${REQUIRED_OAUTH_SCOPE}"`,
  ];
  if (error) parameters.push(`error="${error}"`);
  if (description) parameters.push(`error_description="${description}"`);
  return `Bearer ${parameters.join(", ")}`;
}

function unauthorized(error?: "invalid_token", description?: string): Response {
  return jsonResponse(
    { error: error ?? "authorization_required" },
    401,
    { "WWW-Authenticate": bearerChallenge(error, description) },
  );
}

async function validateAccessToken(request: Request): Promise<Response | null> {
  const authorization = request.headers.get("authorization");
  if (!authorization?.startsWith("Bearer ") || authorization.length <= 7) {
    return unauthorized();
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const publishableKey = Deno.env.get("SUPABASE_PUBLISHABLE_KEY") ??
    Deno.env.get("SUPABASE_ANON_KEY");
  if (!supabaseUrl || !publishableKey) {
    return jsonResponse({ error: "authentication service unavailable" }, 503);
  }

  const response = await fetch(`${supabaseUrl}/auth/v1/user`, {
    headers: { apikey: publishableKey, authorization },
  });
  if (!response.ok) {
    return unauthorized(
      "invalid_token",
      "Supabase access token is invalid or expired",
    );
  }
  return null;
}

type RuntimeRpcResult =
  | { ok: true; data: unknown }
  | { ok: false; status: number; message: string };

async function callRuntimeRpc(
  request: Request,
  functionName: string,
  body: Record<string, unknown>,
): Promise<RuntimeRpcResult> {
  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const publishableKey = Deno.env.get("SUPABASE_PUBLISHABLE_KEY") ??
    Deno.env.get("SUPABASE_ANON_KEY");
  const authorization = request.headers.get("authorization");
  if (!supabaseUrl || !publishableKey || !authorization) {
    return {
      ok: false,
      status: 401,
      message: "authenticated Supabase session required",
    };
  }

  const response = await fetch(
    `${supabaseUrl}/rest/v1/rpc/${functionName}`,
    {
      method: "POST",
      headers: {
        "content-type": "application/json",
        apikey: publishableKey,
        authorization,
      },
      body: JSON.stringify(body),
    },
  );
  if (!response.ok) {
    const problem = await response.json().catch(() => ({
      message: "query failed",
    }));
    const message = typeof problem?.message === "string"
      ? problem.message
      : "query failed";
    return { ok: false, status: response.status, message };
  }
  return { ok: true, data: await response.json() };
}

async function callApprovedQuery(
  request: Request,
  query: string,
  limit: number,
): Promise<RuntimeRpcResult> {
  return await callRuntimeRpc(request, "scaler_query_approved", {
    p_query: query,
    p_limit: limit,
  });
}

function recordValue(value: unknown): Record<string, unknown> | null {
  return typeof value === "object" && value !== null && !Array.isArray(value)
    ? value as Record<string, unknown>
    : null;
}

async function submitKnowledgeProposal(
  request: Request,
  body: Record<string, unknown>,
): Promise<RuntimeRpcResult> {
  const prepared = await callRuntimeRpc(
    request,
    "scaler_prepare_knowledge_proposal",
    body,
  );
  if (!prepared.ok) return prepared;

  const preparedData = recordValue(prepared.data);
  const intentId = preparedData?.intent_id;
  const payloadText = preparedData?.canonical_payload_text;
  const storageBucket = preparedData?.storage_bucket;
  const storagePath = preparedData?.storage_object_path;
  if (
    !validUuid(intentId) || typeof payloadText !== "string" ||
    storageBucket !== "knowledge-artifacts-private" ||
    typeof storagePath !== "string"
  ) {
    return {
      ok: false,
      status: 500,
      message:
        "proposal preparation returned invalid immutable payload metadata",
    };
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !serviceRoleKey) {
    return {
      ok: false,
      status: 503,
      message: "private proposal storage is unavailable",
    };
  }
  const encodedPath = storagePath.split("/").map(encodeURIComponent).join("/");
  const upload = await fetch(
    `${supabaseUrl}/storage/v1/object/${storageBucket}/${encodedPath}`,
    {
      method: "POST",
      headers: {
        apikey: serviceRoleKey,
        authorization: `Bearer ${serviceRoleKey}`,
        "content-type": "application/json",
        "x-upsert": "false",
      },
      body: payloadText,
    },
  );
  if (!upload.ok) {
    const problem = await upload.json().catch(() => ({
      message: "private proposal storage upload failed",
    }));
    return {
      ok: false,
      status: upload.status,
      message: typeof problem?.message === "string"
        ? problem.message
        : "private proposal storage upload failed",
    };
  }

  return await callRuntimeRpc(request, "scaler_finalize_knowledge_proposal", {
    p_intent_id: intentId,
  });
}

function validUuid(value: unknown): value is string {
  return typeof value === "string" &&
    /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
      .test(value);
}

function validSha256(value: unknown): value is string {
  return typeof value === "string" && /^[0-9a-f]{64}$/.test(value);
}

function runtimeRpcResponse(
  id: JsonRpcRequest["id"],
  result: RuntimeRpcResult,
): Response {
  if (!result.ok) {
    return jsonResponse({
      jsonrpc: "2.0",
      id,
      result: {
        content: [{ type: "text", text: result.message }],
        isError: true,
      },
    }, result.status === 401 ? 401 : result.status === 403 ? 403 : 400);
  }
  return jsonResponse({
    jsonrpc: "2.0",
    id,
    result: {
      content: [{ type: "text", text: JSON.stringify(result.data) }],
      structuredContent: result.data,
      isError: false,
    },
  });
}

Deno.serve(async (request: Request) => {
  if (!originAllowed(request)) {
    return jsonResponse({ error: "origin denied" }, 403);
  }
  const authFailure = await validateAccessToken(request);
  if (authFailure) return authFailure;
  if (request.method === "GET") {
    return new Response(null, { status: 405, headers: { allow: "POST" } });
  }
  if (request.method !== "POST") return new Response(null, { status: 405 });

  let message: JsonRpcRequest;
  try {
    message = await request.json();
  } catch {
    return rpcError(null, -32700, "Parse error");
  }
  if (message.jsonrpc !== "2.0" || typeof message.method !== "string") {
    return rpcError(message.id, -32600, "Invalid Request");
  }
  if (message.id === undefined) return new Response(null, { status: 202 });

  if (message.method === "initialize") {
    return jsonResponse(
      {
        jsonrpc: "2.0",
        id: message.id,
        result: {
          protocolVersion: MCP_PROTOCOL_VERSION,
          capabilities: { tools: { listChanged: false } },
          serverInfo: {
            name: "vernier-scaler",
            version: "0.4.0",
            description:
              "Approved-current Vernier retrieval, governed candidates, and Auth-bound policy approvals",
            websiteUrl: MCP_RESOURCE_URL,
          },
        },
      },
      200,
      { "MCP-Protocol-Version": MCP_PROTOCOL_VERSION },
    );
  }
  if (message.method === "ping") {
    return jsonResponse({ jsonrpc: "2.0", id: message.id, result: {} });
  }
  if (message.method === "tools/list") {
    return jsonResponse({
      jsonrpc: "2.0",
      id: message.id,
      result: {
        tools: [
          {
            name: "search_approved_knowledge",
            title: "Search approved Vernier knowledge",
            description:
              "Returns only current human-approved claims, relationships, and plan options with source references.",
            annotations: {
              readOnlyHint: true,
              destructiveHint: false,
              idempotentHint: true,
              openWorldHint: false,
            },
            inputSchema: {
              type: "object",
              properties: {
                query: { type: "string", default: "" },
                limit: {
                  type: "integer",
                  minimum: 1,
                  maximum: 50,
                  default: 20,
                },
              },
              additionalProperties: false,
            },
          },
          {
            name: "request_query_grant",
            title: "Request a temporary query grant",
            description:
              "CTO-only request for a 24-hour approved-current read grant. It grants no access until the CEO and CTO independently approve it.",
            annotations: {
              readOnlyHint: false,
              destructiveHint: false,
              idempotentHint: false,
              openWorldHint: false,
            },
            inputSchema: {
              type: "object",
              properties: {
                rationale: { type: "string", minLength: 1, maxLength: 1000 },
              },
              required: ["rationale"],
              additionalProperties: false,
            },
          },
          {
            name: "review_query_grant",
            title: "Review a query grant request",
            description:
              "Shows the exact scope, validity window, payload hash, and current CEO/CTO decision state without granting access.",
            annotations: {
              readOnlyHint: true,
              destructiveHint: false,
              idempotentHint: true,
              openWorldHint: false,
            },
            inputSchema: {
              type: "object",
              properties: {
                request_id: { type: "string", format: "uuid" },
              },
              required: ["request_id"],
              additionalProperties: false,
            },
          },
          {
            name: "confirm_query_grant",
            title: "Approve or reject a query grant",
            description:
              "Appends the authenticated CEO or CTO decision. The second approval atomically activates the constrained grant.",
            annotations: {
              readOnlyHint: false,
              destructiveHint: false,
              idempotentHint: false,
              openWorldHint: false,
            },
            inputSchema: {
              type: "object",
              properties: {
                request_id: { type: "string", format: "uuid" },
                decision: { type: "string", enum: ["approve", "reject"] },
                rationale: { type: "string", minLength: 1, maxLength: 1000 },
              },
              required: ["request_id", "decision", "rationale"],
              additionalProperties: false,
            },
          },
          {
            name: "review_u02_policy_candidate",
            title: "Review the exact U02 policy candidate",
            description:
              "Returns the complete retention and Storage-backup candidate, its exact payload hash, and both document hashes. This does not approve or create official policy.",
            annotations: {
              readOnlyHint: true,
              destructiveHint: false,
              idempotentHint: true,
              openWorldHint: false,
            },
            inputSchema: {
              type: "object",
              properties: {
                candidate_id: { type: "string", format: "uuid" },
              },
              required: ["candidate_id"],
              additionalProperties: false,
            },
          },
          {
            name: "request_u02_policy_approval",
            title: "Request U02 policy approval",
            description:
              "CEO-only request for the exact reviewed U02 candidate. No policy is created until CEO and CTO independently confirm the same hash from active bound Auth sessions.",
            annotations: {
              readOnlyHint: false,
              destructiveHint: false,
              idempotentHint: false,
              openWorldHint: false,
            },
            inputSchema: {
              type: "object",
              properties: {
                candidate_id: { type: "string", format: "uuid" },
                expected_candidate_payload_hash: {
                  type: "string",
                  pattern: "^[0-9a-f]{64}$",
                },
                rationale: { type: "string", minLength: 1, maxLength: 1000 },
              },
              required: [
                "candidate_id",
                "expected_candidate_payload_hash",
                "rationale",
              ],
              additionalProperties: false,
            },
          },
          {
            name: "review_u02_policy_approval",
            title: "Review a U02 policy approval request",
            description:
              "Returns the full bound candidate, request hash, approval deadline, and current CEO/CTO decision state without changing policy state.",
            annotations: {
              readOnlyHint: true,
              destructiveHint: false,
              idempotentHint: true,
              openWorldHint: false,
            },
            inputSchema: {
              type: "object",
              properties: {
                request_id: { type: "string", format: "uuid" },
              },
              required: ["request_id"],
              additionalProperties: false,
            },
          },
          {
            name: "confirm_u02_policy_approval",
            title: "Approve or reject the exact U02 policy candidate",
            description:
              "Appends the current CEO or CTO Auth decision for the exact candidate hash. The second approval atomically creates both policies, but never backup or U02 closure evidence.",
            annotations: {
              readOnlyHint: false,
              destructiveHint: false,
              idempotentHint: false,
              openWorldHint: false,
            },
            inputSchema: {
              type: "object",
              properties: {
                request_id: { type: "string", format: "uuid" },
                decision: { type: "string", enum: ["approve", "reject"] },
                expected_candidate_payload_hash: {
                  type: "string",
                  pattern: "^[0-9a-f]{64}$",
                },
                rationale: { type: "string", minLength: 1, maxLength: 1000 },
              },
              required: [
                "request_id",
                "decision",
                "expected_candidate_payload_hash",
                "rationale",
              ],
              additionalProperties: false,
            },
          },
          {
            name: "request_proposal_grant",
            title: "Request a candidate proposal grant",
            description:
              "Requests a 1-to-30-day candidate-only write grant. A different CEO or CTO must approve before any proposal can be submitted.",
            annotations: {
              readOnlyHint: false,
              destructiveHint: false,
              idempotentHint: false,
              openWorldHint: false,
            },
            inputSchema: {
              type: "object",
              properties: {
                duration_days: {
                  type: "integer",
                  minimum: 1,
                  maximum: 30,
                  default: 7,
                },
                rationale: { type: "string", minLength: 1, maxLength: 1000 },
              },
              required: ["rationale"],
              additionalProperties: false,
            },
          },
          {
            name: "review_proposal_grant",
            title: "Review a candidate proposal grant",
            description:
              "Shows the exact candidate-only scope, owner, expiry, payload hash, and approval state without granting access.",
            annotations: {
              readOnlyHint: true,
              destructiveHint: false,
              idempotentHint: true,
              openWorldHint: false,
            },
            inputSchema: {
              type: "object",
              properties: {
                request_id: { type: "string", format: "uuid" },
              },
              required: ["request_id"],
              additionalProperties: false,
            },
          },
          {
            name: "confirm_proposal_grant",
            title: "Approve or reject a candidate proposal grant",
            description:
              "Appends a bound CEO or CTO decision. CEO and CTO owners require the other representative; every requester is barred from self-approval.",
            annotations: {
              readOnlyHint: false,
              destructiveHint: false,
              idempotentHint: false,
              openWorldHint: false,
            },
            inputSchema: {
              type: "object",
              properties: {
                request_id: { type: "string", format: "uuid" },
                decision: { type: "string", enum: ["approve", "reject"] },
                rationale: { type: "string", minLength: 1, maxLength: 1000 },
              },
              required: ["request_id", "decision", "rationale"],
              additionalProperties: false,
            },
          },
          {
            name: "submit_knowledge_proposal",
            title: "Submit a Vernier candidate knowledge proposal",
            description:
              "Stores an immutable source payload and creates only a low-risk candidate. It cannot write official knowledge, confidential/legal/restricted material, finance records, or security-sensitive operations.",
            annotations: {
              readOnlyHint: false,
              destructiveHint: false,
              idempotentHint: false,
              openWorldHint: false,
            },
            inputSchema: {
              type: "object",
              properties: {
                proposal_kind: {
                  type: "string",
                  enum: [
                    "claim",
                    "relationship",
                    "plan",
                    "meeting",
                    "activity",
                    "external_signal",
                    "structure_proposal",
                    "other",
                  ],
                },
                section_slug: {
                  type: "string",
                  pattern: "^[a-z][a-z0-9_]{1,63}$",
                  description:
                    "Extensible section key such as blueprint, bm, product, market, operations, meeting, or technology.",
                },
                title: { type: "string", minLength: 1, maxLength: 300 },
                content: { type: "string", minLength: 1, maxLength: 30000 },
                epistemic_status: {
                  type: "string",
                  enum: ["unknown", "observed", "inferred", "disputed"],
                  default: "observed",
                },
                importance: {
                  type: "integer",
                  minimum: 30,
                  maximum: 69,
                  default: 50,
                },
                source_note: { type: "string", maxLength: 2000 },
              },
              required: ["proposal_kind", "section_slug", "title", "content"],
              additionalProperties: false,
            },
          },
          {
            name: "list_my_knowledge_proposals",
            title: "List my Vernier candidate and proposed knowledge",
            description:
              "Lists candidate and payload-consented proposed knowledge submitted by the currently bound Scaler actor.",
            annotations: {
              readOnlyHint: true,
              destructiveHint: false,
              idempotentHint: true,
              openWorldHint: false,
            },
            inputSchema: {
              type: "object",
              properties: {
                limit: {
                  type: "integer",
                  minimum: 1,
                  maximum: 50,
                  default: 20,
                },
              },
              additionalProperties: false,
            },
          },
          {
            name: "review_knowledge_proposal",
            title: "Review an exact candidate before consent",
            description:
              "Returns the complete candidate review snapshot, immutable payload hash, source lineage, importance, and risk flags. This read does not change governance state.",
            annotations: {
              readOnlyHint: true,
              destructiveHint: false,
              idempotentHint: true,
              openWorldHint: false,
            },
            inputSchema: {
              type: "object",
              properties: {
                proposal_id: { type: "string", format: "uuid" },
              },
              required: ["proposal_id"],
              additionalProperties: false,
            },
          },
          {
            name: "consent_knowledge_proposal",
            title: "Consent one exact candidate to proposed",
            description:
              "Use only after the authenticated owner explicitly agrees to the exact review snapshot and payload hash. Records the human consent and changes candidate to proposed; it never approves official knowledge.",
            annotations: {
              readOnlyHint: false,
              destructiveHint: false,
              idempotentHint: true,
              openWorldHint: false,
            },
            inputSchema: {
              type: "object",
              properties: {
                proposal_id: { type: "string", format: "uuid" },
                expected_payload_hash: {
                  type: "string",
                  pattern: "^[0-9a-f]{64}$",
                },
                rationale: { type: "string", minLength: 1, maxLength: 1000 },
              },
              required: ["proposal_id", "expected_payload_hash", "rationale"],
              additionalProperties: false,
            },
          },
        ],
      },
    });
  }
  if (message.method === "tools/call") {
    const params = message.params ?? {};
    const args =
      typeof params.arguments === "object" && params.arguments !== null
        ? params.arguments as Record<string, unknown>
        : {};
    if (params.name === "search_approved_knowledge") {
      if (args.query !== undefined && typeof args.query !== "string") {
        return rpcError(message.id, -32602, "query must be a string");
      }
      if (
        args.limit !== undefined &&
        (!Number.isInteger(args.limit) || Number(args.limit) < 1 ||
          Number(args.limit) > 50)
      ) {
        return rpcError(
          message.id,
          -32602,
          "limit must be an integer from 1 to 50",
        );
      }
      return runtimeRpcResponse(
        message.id,
        await callApprovedQuery(
          request,
          String(args.query ?? ""),
          Number(args.limit ?? 20),
        ),
      );
    }
    if (params.name === "request_query_grant") {
      if (
        typeof args.rationale !== "string" ||
        args.rationale.trim().length < 1 ||
        args.rationale.length > 1000
      ) {
        return rpcError(
          message.id,
          -32602,
          "rationale must contain 1 to 1000 characters",
        );
      }
      return runtimeRpcResponse(
        message.id,
        await callRuntimeRpc(request, "scaler_request_query_grant", {
          p_rationale: args.rationale,
        }),
      );
    }
    if (params.name === "review_query_grant") {
      if (!validUuid(args.request_id)) {
        return rpcError(message.id, -32602, "request_id must be a UUID");
      }
      return runtimeRpcResponse(
        message.id,
        await callRuntimeRpc(request, "scaler_review_query_grant", {
          p_request_id: args.request_id,
        }),
      );
    }
    if (params.name === "confirm_query_grant") {
      if (!validUuid(args.request_id)) {
        return rpcError(message.id, -32602, "request_id must be a UUID");
      }
      if (args.decision !== "approve" && args.decision !== "reject") {
        return rpcError(
          message.id,
          -32602,
          "decision must be approve or reject",
        );
      }
      if (
        typeof args.rationale !== "string" ||
        args.rationale.trim().length < 1 ||
        args.rationale.length > 1000
      ) {
        return rpcError(
          message.id,
          -32602,
          "rationale must contain 1 to 1000 characters",
        );
      }
      return runtimeRpcResponse(
        message.id,
        await callRuntimeRpc(request, "scaler_confirm_query_grant", {
          p_request_id: args.request_id,
          p_decision: args.decision,
          p_rationale: args.rationale,
        }),
      );
    }
    if (params.name === "review_u02_policy_candidate") {
      if (!validUuid(args.candidate_id)) {
        return rpcError(message.id, -32602, "candidate_id must be a UUID");
      }
      return runtimeRpcResponse(
        message.id,
        await callRuntimeRpc(request, "scaler_review_u02_policy_candidate", {
          p_candidate_id: args.candidate_id,
        }),
      );
    }
    if (params.name === "request_u02_policy_approval") {
      if (!validUuid(args.candidate_id)) {
        return rpcError(message.id, -32602, "candidate_id must be a UUID");
      }
      if (!validSha256(args.expected_candidate_payload_hash)) {
        return rpcError(
          message.id,
          -32602,
          "expected_candidate_payload_hash must be a lowercase SHA-256",
        );
      }
      if (
        typeof args.rationale !== "string" ||
        args.rationale.trim().length < 1 || args.rationale.length > 1000
      ) {
        return rpcError(
          message.id,
          -32602,
          "rationale must contain 1 to 1000 characters",
        );
      }
      return runtimeRpcResponse(
        message.id,
        await callRuntimeRpc(request, "scaler_request_u02_policy_approval", {
          p_candidate_id: args.candidate_id,
          p_expected_candidate_payload_hash:
            args.expected_candidate_payload_hash,
          p_rationale: args.rationale,
        }),
      );
    }
    if (params.name === "review_u02_policy_approval") {
      if (!validUuid(args.request_id)) {
        return rpcError(message.id, -32602, "request_id must be a UUID");
      }
      return runtimeRpcResponse(
        message.id,
        await callRuntimeRpc(request, "scaler_review_u02_policy_approval", {
          p_request_id: args.request_id,
        }),
      );
    }
    if (params.name === "confirm_u02_policy_approval") {
      if (!validUuid(args.request_id)) {
        return rpcError(message.id, -32602, "request_id must be a UUID");
      }
      if (args.decision !== "approve" && args.decision !== "reject") {
        return rpcError(
          message.id,
          -32602,
          "decision must be approve or reject",
        );
      }
      if (!validSha256(args.expected_candidate_payload_hash)) {
        return rpcError(
          message.id,
          -32602,
          "expected_candidate_payload_hash must be a lowercase SHA-256",
        );
      }
      if (
        typeof args.rationale !== "string" ||
        args.rationale.trim().length < 1 || args.rationale.length > 1000
      ) {
        return rpcError(
          message.id,
          -32602,
          "rationale must contain 1 to 1000 characters",
        );
      }
      return runtimeRpcResponse(
        message.id,
        await callRuntimeRpc(request, "scaler_confirm_u02_policy_approval", {
          p_request_id: args.request_id,
          p_decision: args.decision,
          p_expected_candidate_payload_hash:
            args.expected_candidate_payload_hash,
          p_rationale: args.rationale,
        }),
      );
    }
    if (params.name === "request_proposal_grant") {
      if (
        args.duration_days !== undefined &&
        (!Number.isInteger(args.duration_days) ||
          Number(args.duration_days) < 1 ||
          Number(args.duration_days) > 30)
      ) {
        return rpcError(
          message.id,
          -32602,
          "duration_days must be an integer from 1 to 30",
        );
      }
      if (
        typeof args.rationale !== "string" ||
        args.rationale.trim().length < 1 || args.rationale.length > 1000
      ) {
        return rpcError(
          message.id,
          -32602,
          "rationale must contain 1 to 1000 characters",
        );
      }
      return runtimeRpcResponse(
        message.id,
        await callRuntimeRpc(request, "scaler_request_proposal_grant", {
          p_duration_days: Number(args.duration_days ?? 7),
          p_rationale: args.rationale,
        }),
      );
    }
    if (params.name === "review_proposal_grant") {
      if (!validUuid(args.request_id)) {
        return rpcError(message.id, -32602, "request_id must be a UUID");
      }
      return runtimeRpcResponse(
        message.id,
        await callRuntimeRpc(request, "scaler_review_proposal_grant", {
          p_request_id: args.request_id,
        }),
      );
    }
    if (params.name === "confirm_proposal_grant") {
      if (!validUuid(args.request_id)) {
        return rpcError(message.id, -32602, "request_id must be a UUID");
      }
      if (args.decision !== "approve" && args.decision !== "reject") {
        return rpcError(
          message.id,
          -32602,
          "decision must be approve or reject",
        );
      }
      if (
        typeof args.rationale !== "string" ||
        args.rationale.trim().length < 1 || args.rationale.length > 1000
      ) {
        return rpcError(
          message.id,
          -32602,
          "rationale must contain 1 to 1000 characters",
        );
      }
      return runtimeRpcResponse(
        message.id,
        await callRuntimeRpc(request, "scaler_confirm_proposal_grant", {
          p_request_id: args.request_id,
          p_decision: args.decision,
          p_rationale: args.rationale,
        }),
      );
    }
    if (params.name === "submit_knowledge_proposal") {
      const allowedKinds = new Set([
        "claim",
        "relationship",
        "plan",
        "meeting",
        "activity",
        "external_signal",
        "structure_proposal",
        "other",
      ]);
      const allowedEpistemicStatuses = new Set([
        "unknown",
        "observed",
        "inferred",
        "disputed",
      ]);
      if (
        typeof args.proposal_kind !== "string" ||
        !allowedKinds.has(args.proposal_kind)
      ) {
        return rpcError(message.id, -32602, "proposal_kind is unsupported");
      }
      if (
        typeof args.section_slug !== "string" ||
        !/^[a-z][a-z0-9_]{1,63}$/.test(args.section_slug)
      ) {
        return rpcError(message.id, -32602, "section_slug is invalid");
      }
      if (
        typeof args.title !== "string" || args.title.trim().length < 1 ||
        args.title.length > 300
      ) {
        return rpcError(
          message.id,
          -32602,
          "title must contain 1 to 300 characters",
        );
      }
      if (
        typeof args.content !== "string" || args.content.trim().length < 1 ||
        args.content.length > 30000
      ) {
        return rpcError(
          message.id,
          -32602,
          "content must contain 1 to 30000 characters",
        );
      }
      if (
        args.epistemic_status !== undefined &&
        (typeof args.epistemic_status !== "string" ||
          !allowedEpistemicStatuses.has(args.epistemic_status))
      ) {
        return rpcError(message.id, -32602, "epistemic_status is invalid");
      }
      if (
        args.importance !== undefined &&
        (!Number.isInteger(args.importance) || Number(args.importance) < 30 ||
          Number(args.importance) > 69)
      ) {
        return rpcError(
          message.id,
          -32602,
          "importance must be an integer from 30 to 69",
        );
      }
      if (
        args.source_note !== undefined &&
        (typeof args.source_note !== "string" || args.source_note.length > 2000)
      ) {
        return rpcError(
          message.id,
          -32602,
          "source_note must contain at most 2000 characters",
        );
      }
      return runtimeRpcResponse(
        message.id,
        await submitKnowledgeProposal(request, {
          p_proposal_kind: args.proposal_kind,
          p_section_slug: args.section_slug,
          p_title: args.title,
          p_content: args.content,
          p_epistemic_status: args.epistemic_status ?? "observed",
          p_importance: Number(args.importance ?? 50),
          p_source_note: args.source_note ?? null,
        }),
      );
    }
    if (params.name === "list_my_knowledge_proposals") {
      if (
        args.limit !== undefined &&
        (!Number.isInteger(args.limit) || Number(args.limit) < 1 ||
          Number(args.limit) > 50)
      ) {
        return rpcError(
          message.id,
          -32602,
          "limit must be an integer from 1 to 50",
        );
      }
      return runtimeRpcResponse(
        message.id,
        await callRuntimeRpc(request, "scaler_list_my_knowledge_proposals", {
          p_limit: Number(args.limit ?? 20),
        }),
      );
    }
    if (params.name === "review_knowledge_proposal") {
      if (!validUuid(args.proposal_id)) {
        return rpcError(message.id, -32602, "proposal_id must be a UUID");
      }
      return runtimeRpcResponse(
        message.id,
        await callRuntimeRpc(request, "scaler_review_knowledge_proposal", {
          p_proposal_id: args.proposal_id,
        }),
      );
    }
    if (params.name === "consent_knowledge_proposal") {
      if (!validUuid(args.proposal_id)) {
        return rpcError(message.id, -32602, "proposal_id must be a UUID");
      }
      if (
        typeof args.expected_payload_hash !== "string" ||
        !/^[0-9a-f]{64}$/.test(args.expected_payload_hash)
      ) {
        return rpcError(
          message.id,
          -32602,
          "expected_payload_hash must be a lowercase SHA-256 value",
        );
      }
      if (
        typeof args.rationale !== "string" ||
        args.rationale.trim().length < 1 || args.rationale.length > 1000
      ) {
        return rpcError(
          message.id,
          -32602,
          "rationale must contain 1 to 1000 characters",
        );
      }
      return runtimeRpcResponse(
        message.id,
        await callRuntimeRpc(request, "scaler_consent_knowledge_proposal", {
          p_proposal_id: args.proposal_id,
          p_expected_payload_hash: args.expected_payload_hash,
          p_rationale: args.rationale,
        }),
      );
    }
    return rpcError(message.id, -32602, "Unknown tool");
  }
  return rpcError(message.id, -32601, "Method not found");
});
