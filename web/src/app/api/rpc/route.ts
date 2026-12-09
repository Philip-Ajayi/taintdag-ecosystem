import { NextRequest, NextResponse } from "next/server";

const ALLOWED_RPC_HOSTS = new Set([
  "127.0.0.1",
  "localhost",
  "rpc.onyx.testnets.gno.land",
  "rpc.latest.testnets.gno.land",
  "rpc.gno.land",
]);

function isAllowedTarget(rawUrl: string): boolean {
  try {
    const parsed = new URL(rawUrl);
    if (parsed.protocol !== "http:" && parsed.protocol !== "https:") return false;
    if (ALLOWED_RPC_HOSTS.has(parsed.hostname)) return true;
    const customAllow = (process.env.TAINTDAG_ALLOWED_RPC_HOSTS || "")
      .split(",")
      .map((s) => s.trim())
      .filter(Boolean);
    return customAllow.includes(parsed.hostname);
  } catch {
    return false;
  }
}

export async function POST(req: NextRequest) {
  try {
    const queryTarget = req.nextUrl.searchParams.get("target");
    const body = await req.json();

    const targetRpc = queryTarget || (typeof body?.targetRpc === "string" ? body.targetRpc : "");
    const rpcPayload = queryTarget ? body : body?.rpcPayload;

    if (!targetRpc || !isAllowedTarget(targetRpc) || !rpcPayload || typeof rpcPayload !== "object") {
      return NextResponse.json({ error: "Disallowed or malformed RPC target" }, { status: 400 });
    }

    const upstream = await fetch(targetRpc, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(rpcPayload),
      cache: "no-store",
    });

    const text = await upstream.text();
    return new NextResponse(text, {
      status: upstream.status,
      headers: { "Content-Type": "application/json" },
    });
  } catch (err) {
    return NextResponse.json(
      { error: err instanceof Error ? err.message : "RPC proxy failure" },
      { status: 502 }
    );
  }
}
