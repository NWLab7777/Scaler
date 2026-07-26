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

function validUuid(value: unknown): value is string {
  return typeof value === "string" &&
    /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
      .test(value);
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
            version: "0.1.0",
            description: "Approved-current Vernier knowledge retrieval",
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
    return rpcError(message.id, -32602, "Unknown tool");
  }
  return rpcError(message.id, -32601, "Method not found");
});
