const CONVEX_URL = "https://exuberant-parakeet-137.convex.cloud";
const MUTATION_PATH = "src/connect:validateAndExchangeToken";

const readToken = (req) => {
  if (req.method === "GET" && req.query?.token) {
    return req.query.token;
  }

  if (!req.body) {
    return "";
  }

  if (typeof req.body === "string") {
    try {
      const parsed = JSON.parse(req.body);
      return parsed?.token || "";
    } catch {
      return "";
    }
  }

  return req.body.token || "";
};

module.exports = async (req, res) => {
  if (req.method !== "POST" && req.method !== "GET") {
    res.setHeader("Allow", "GET, POST");
    return res.status(405).json({ error: "Method not allowed" });
  }

  const token = readToken(req);
  if (!token) {
    return res.status(400).json({ error: "Missing token" });
  }

  try {
    const response = await fetch(`${CONVEX_URL}/api/mutation`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        path: MUTATION_PATH,
        args: { token },
      }),
    });

    const payload = await response.json();

    if (!response.ok || payload?.errorMessage) {
      const message = payload?.errorMessage || "Token exchange failed";
      return res.status(400).json({ error: message });
    }

    res.setHeader("Cache-Control", "no-store");
    
    // payload.value contains the full Convex response: { valid, apiKey, userId, mcpUrl, ... }
    const result = payload.value;
    if (!result?.valid || !result?.apiKey) {
      return res.status(400).json({ error: result?.error || "Token exchange failed" });
    }
    
    return res.status(200).json({ apiKey: result.apiKey });
  } catch (error) {
    return res.status(500).json({ error: "Token exchange failed" });
  }
};
