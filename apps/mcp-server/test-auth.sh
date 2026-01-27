#!/bin/bash
# Quick auth test for MCP server

echo "Testing MCP server auth..."
echo ""

# Start server in background with test token
export CONVEX_URL="https://test.convex.cloud"
export MCP_AUTH_TOKEN="test-token-12345"
export PORT=3001

echo "Starting server on port $PORT..."
npm start &
SERVER_PID=$!

# Wait for server to start
sleep 3

echo ""
echo "1. Testing health endpoint (no auth required)..."
curl -s http://localhost:$PORT/health | jq '.'

echo ""
echo "2. Testing /sse without auth (should fail)..."
curl -s -w "\nHTTP Status: %{http_code}\n" http://localhost:$PORT/sse

echo ""
echo "3. Testing /sse with wrong token (should fail)..."
curl -s -w "\nHTTP Status: %{http_code}\n" -H "Authorization: Bearer wrong-token" http://localhost:$PORT/sse

echo ""
echo "4. Testing /sse with correct token (should succeed and start SSE)..."
curl -s -w "\nHTTP Status: %{http_code}\n" -H "Authorization: Bearer test-token-12345" http://localhost:$PORT/sse &
CURL_PID=$!
sleep 2
kill $CURL_PID 2>/dev/null

echo ""
echo "Stopping server..."
kill $SERVER_PID
wait $SERVER_PID 2>/dev/null

echo ""
echo "Auth test complete!"
