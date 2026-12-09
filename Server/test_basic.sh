#!/bin/bash

# Colors for output
GREEN='\033[0;32m'
RED='\033[0;31m'
NC='\033[0m' # No Color

BASE_URL="http://127.0.0.1:8080"

echo "Testing basic Vapor server endpoints..."

# Test 1: Health Check
echo -n "1. Health check: "
response=$(curl -s -o /dev/null -w "%{http_code}" "$BASE_URL/health")
if [ "$response" = "200" ]; then
    echo -e "${GREEN}✅ OK${NC} (Status: $response)"
else
    echo -e "${RED}❌ FAIL${NC} (Status: $response)"
fi

# Test 2: Login with test user
echo -n "2. Login test: "
response=$(curl -s -w "\n%{http_code}" -X POST "$BASE_URL/login" \
    -H "Content-Type: application/json" \
    -d '{"username":"user@example.com","password":"password123"}')
http_code=$(echo "$response" | tail -n1)
if [ "$http_code" = "200" ]; then
    echo -e "${GREEN}✅ OK${NC} (Status: $http_code)"
    token=$(echo "$response" | head -n1 | grep -o '"token":"[^"]*' | cut -d'"' -f4)
    echo "   Token: ${token:0:20}..."
else
    echo -e "${RED}❌ FAIL${NC} (Status: $http_code)"
fi

# Test 3: Token validation
echo -n "3. Token validation: "
response=$(curl -s -w "\n%{http_code}" -X GET "$BASE_URL/verify" \
    -H "Authorization: Bearer $token")
http_code=$(echo "$response" | tail -n1)
if [ "$http_code" = "200" ]; then
    echo -e "${GREEN}✅ OK${NC} (Status: $http_code)"
else
    echo -e "${RED}❌ FAIL${NC} (Status: $http_code)"
fi

# Test 4: Protected API endpoint
echo -n "4. Protected endpoint: "
response=$(curl -s -w "\n%{http_code}" -X GET "$BASE_URL/api/profile" \
    -H "Authorization: Bearer $token")
http_code=$(echo "$response" | tail -n1)
if [ "$http_code" = "200" ]; then
    echo -e "${GREEN}✅ OK${NC} (Status: $http_code)"
else
    echo -e "${RED}❌ FAIL${NC} (Status: $http_code)"
fi

echo -e "\nBasic tests complete!"