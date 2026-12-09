#!/bin/bash

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Base URL
BASE_URL="http://127.0.0.1:8080"

# Test data
TEST_EMAIL="test_$(date +%s)@example.com"
TEST_PASSWORD="testpassword123"
TEST_NAME="Test User"

# Variables to store tokens and IDs
ACCESS_TOKEN=""
REFRESH_TOKEN=""
USER_ID=""
ADMIN_TOKEN=""

# Function to print section headers
print_section() {
    echo -e "\n${BLUE}========================================${NC}"
    echo -e "${BLUE}$1${NC}"
    echo -e "${BLUE}========================================${NC}\n"
}

# Function to print test results
print_result() {
    if [ $1 -eq 0 ]; then
        echo -e "${GREEN}✅ $2${NC}"
    else
        echo -e "${RED}❌ $2${NC}"
    fi
}

# Function to extract value from JSON
extract_json() {
    echo "$1" | grep -o "\"$2\":[^,}]*" | sed "s/\"$2\"://g" | sed 's/"//g' | sed 's/^ *//g'
}

# Start testing
echo -e "${YELLOW}🧪 Vapor Authentication Server Test Suite${NC}"
echo -e "${YELLOW}Testing server at: $BASE_URL${NC}"

# Test 1: Health Check
print_section "1. HEALTH CHECK"
response=$(curl -s -w "\n%{http_code}" "$BASE_URL/health")
http_code=$(echo "$response" | tail -n1)
body=$(echo "$response" | sed '$d')
print_result $([ "$http_code" = "200" ] && echo 0 || echo 1) "Health check - Status: $http_code"
echo "Response: $body"

# Test 2: User Registration
print_section "2. USER REGISTRATION"
response=$(curl -s -w "\n%{http_code}" -X POST "$BASE_URL/auth/register" \
    -H "Content-Type: application/json" \
    -d "{\"email\":\"$TEST_EMAIL\",\"password\":\"$TEST_PASSWORD\",\"name\":\"$TEST_NAME\"}")
http_code=$(echo "$response" | tail -n1)
body=$(echo "$response" | sed '$d')
print_result $([ "$http_code" = "200" ] && echo 0 || echo 1) "User registration - Status: $http_code"

if [ "$http_code" = "200" ]; then
    ACCESS_TOKEN=$(extract_json "$body" "token")
    USER_ID=$(extract_json "$body" "user_id")
    REFRESH_TOKEN=$(extract_json "$body" "refresh_token")
    echo "User ID: $USER_ID"
    echo "Access Token: ${ACCESS_TOKEN:0:20}..."
    echo "Refresh Token: ${REFRESH_TOKEN:0:20}..."
fi

# Test 3: Duplicate Registration (should fail)
print_section "3. DUPLICATE REGISTRATION (Should Fail)"
response=$(curl -s -w "\n%{http_code}" -X POST "$BASE_URL/auth/register" \
    -H "Content-Type: application/json" \
    -d "{\"email\":\"$TEST_EMAIL\",\"password\":\"$TEST_PASSWORD\",\"name\":\"$TEST_NAME\"}")
http_code=$(echo "$response" | tail -n1)
body=$(echo "$response" | sed '$d')
print_result $([ "$http_code" = "409" ] && echo 0 || echo 1) "Duplicate registration blocked - Status: $http_code"
echo "Response: $body"

# Test 4: User Login
print_section "4. USER LOGIN"
response=$(curl -s -w "\n%{http_code}" -X POST "$BASE_URL/auth/login" \
    -H "Content-Type: application/json" \
    -d "{\"username\":\"$TEST_EMAIL\",\"password\":\"$TEST_PASSWORD\"}")
http_code=$(echo "$response" | tail -n1)
body=$(echo "$response" | sed '$d')
print_result $([ "$http_code" = "200" ] && echo 0 || echo 1) "User login - Status: $http_code"

if [ "$http_code" = "200" ]; then
    ACCESS_TOKEN=$(extract_json "$body" "token")
    REFRESH_TOKEN=$(extract_json "$body" "refresh_token")
    echo "New Access Token: ${ACCESS_TOKEN:0:20}..."
fi

# Test 5: Legacy Login Endpoint
print_section "5. LEGACY LOGIN ENDPOINT"
response=$(curl -s -w "\n%{http_code}" -X POST "$BASE_URL/login" \
    -H "Content-Type: application/json" \
    -d "{\"username\":\"$TEST_EMAIL\",\"password\":\"$TEST_PASSWORD\"}")
http_code=$(echo "$response" | tail -n1)
print_result $([ "$http_code" = "200" ] && echo 0 || echo 1) "Legacy login endpoint - Status: $http_code"

# Test 6: Invalid Login
print_section "6. INVALID LOGIN"
response=$(curl -s -w "\n%{http_code}" -X POST "$BASE_URL/auth/login" \
    -H "Content-Type: application/json" \
    -d "{\"username\":\"$TEST_EMAIL\",\"password\":\"wrongpassword\"}")
http_code=$(echo "$response" | tail -n1)
body=$(echo "$response" | sed '$d')
print_result $([ "$http_code" = "401" ] && echo 0 || echo 1) "Invalid login rejected - Status: $http_code"
echo "Response: $body"

# Test 7: Token Validation
print_section "7. TOKEN VALIDATION"
response=$(curl -s -w "\n%{http_code}" -X GET "$BASE_URL/verify" \
    -H "Authorization: Bearer $ACCESS_TOKEN")
http_code=$(echo "$response" | tail -n1)
body=$(echo "$response" | sed '$d')
print_result $([ "$http_code" = "200" ] && echo 0 || echo 1) "Token validation - Status: $http_code"
echo "Response: $body"

# Test 8: Invalid Token Validation
print_section "8. INVALID TOKEN VALIDATION"
response=$(curl -s -w "\n%{http_code}" -X GET "$BASE_URL/verify" \
    -H "Authorization: Bearer invalid-token-here")
http_code=$(echo "$response" | tail -n1)
body=$(echo "$response" | sed '$d')
print_result $([ "$http_code" = "200" ] && echo 0 || echo 1) "Invalid token validation - Status: $http_code"
echo "Response: $body"

# Test 9: Get Profile (Protected)
print_section "9. GET PROFILE (Protected)"
response=$(curl -s -w "\n%{http_code}" -X GET "$BASE_URL/profile" \
    -H "Authorization: Bearer $ACCESS_TOKEN")
http_code=$(echo "$response" | tail -n1)
body=$(echo "$response" | sed '$d')
print_result $([ "$http_code" = "200" ] && echo 0 || echo 1) "Get profile - Status: $http_code"
echo "Response: $body"

# Test 10: Get Profile Without Auth (Should Fail)
print_section "10. GET PROFILE WITHOUT AUTH (Should Fail)"
response=$(curl -s -w "\n%{http_code}" -X GET "$BASE_URL/profile")
http_code=$(echo "$response" | tail -n1)
print_result $([ "$http_code" = "401" ] && echo 0 || echo 1) "Unauthorized profile access blocked - Status: $http_code"

# Test 11: Legacy API Profile
print_section "11. LEGACY API PROFILE"
response=$(curl -s -w "\n%{http_code}" -X GET "$BASE_URL/api/profile" \
    -H "Authorization: Bearer $ACCESS_TOKEN")
http_code=$(echo "$response" | tail -n1)
body=$(echo "$response" | sed '$d')
print_result $([ "$http_code" = "200" ] && echo 0 || echo 1) "Legacy API profile - Status: $http_code"

# Test 12: API Data Endpoints
print_section "12. API DATA ENDPOINTS"
# GET
response=$(curl -s -w "\n%{http_code}" -X GET "$BASE_URL/api/data" \
    -H "Authorization: Bearer $ACCESS_TOKEN")
http_code=$(echo "$response" | tail -n1)
print_result $([ "$http_code" = "200" ] && echo 0 || echo 1) "GET /api/data - Status: $http_code"

# POST
response=$(curl -s -w "\n%{http_code}" -X POST "$BASE_URL/api/data" \
    -H "Authorization: Bearer $ACCESS_TOKEN" \
    -H "Content-Type: application/json")
http_code=$(echo "$response" | tail -n1)
print_result $([ "$http_code" = "200" ] && echo 0 || echo 1) "POST /api/data - Status: $http_code"

# Test 13: Change Password
print_section "13. CHANGE PASSWORD"
NEW_PASSWORD="newpassword123"
response=$(curl -s -w "\n%{http_code}" -X POST "$BASE_URL/change-password" \
    -H "Authorization: Bearer $ACCESS_TOKEN" \
    -H "Content-Type: application/json" \
    -d "{\"currentPassword\":\"$TEST_PASSWORD\",\"newPassword\":\"$NEW_PASSWORD\"}")
http_code=$(echo "$response" | tail -n1)
body=$(echo "$response" | sed '$d')
print_result $([ "$http_code" = "200" ] && echo 0 || echo 1) "Change password - Status: $http_code"
echo "Response: $body"

# Test 14: Login with New Password
print_section "14. LOGIN WITH NEW PASSWORD"
response=$(curl -s -w "\n%{http_code}" -X POST "$BASE_URL/auth/login" \
    -H "Content-Type: application/json" \
    -d "{\"username\":\"$TEST_EMAIL\",\"password\":\"$NEW_PASSWORD\"}")
http_code=$(echo "$response" | tail -n1)
print_result $([ "$http_code" = "200" ] && echo 0 || echo 1) "Login with new password - Status: $http_code"

if [ "$http_code" = "200" ]; then
    ACCESS_TOKEN=$(extract_json "$body" "token")
    REFRESH_TOKEN=$(extract_json "$body" "refresh_token")
fi

# Test 15: Token Refresh
print_section "15. TOKEN REFRESH"
response=$(curl -s -w "\n%{http_code}" -X POST "$BASE_URL/auth/refresh" \
    -H "Content-Type: application/json" \
    -d "{\"refreshToken\":\"$REFRESH_TOKEN\"}")
http_code=$(echo "$response" | tail -n1)
body=$(echo "$response" | sed '$d')
print_result $([ "$http_code" = "200" ] && echo 0 || echo 1) "Token refresh - Status: $http_code"

if [ "$http_code" = "200" ]; then
    NEW_ACCESS_TOKEN=$(extract_json "$body" "access_token")
    echo "New Access Token: ${NEW_ACCESS_TOKEN:0:20}..."
    ACCESS_TOKEN=$NEW_ACCESS_TOKEN
fi

# Test 16: Password Reset Request
print_section "16. PASSWORD RESET REQUEST"
response=$(curl -s -w "\n%{http_code}" -X POST "$BASE_URL/auth/forgot-password" \
    -H "Content-Type: application/json" \
    -d "{\"email\":\"$TEST_EMAIL\"}")
http_code=$(echo "$response" | tail -n1)
body=$(echo "$response" | sed '$d')
print_result $([ "$http_code" = "200" ] && echo 0 || echo 1) "Password reset request - Status: $http_code"
echo "Response: $body"

# Test 17: Admin Login
print_section "17. ADMIN LOGIN"
response=$(curl -s -w "\n%{http_code}" -X POST "$BASE_URL/auth/login" \
    -H "Content-Type: application/json" \
    -d "{\"username\":\"admin@example.com\",\"password\":\"admin123\"}")
http_code=$(echo "$response" | tail -n1)
body=$(echo "$response" | sed '$d')
print_result $([ "$http_code" = "200" ] && echo 0 || echo 1) "Admin login - Status: $http_code"

if [ "$http_code" = "200" ]; then
    ADMIN_TOKEN=$(extract_json "$body" "token")
    echo "Admin Token: ${ADMIN_TOKEN:0:20}..."
fi

# Test 18: Admin Endpoints
print_section "18. ADMIN ENDPOINTS"

# List users
response=$(curl -s -w "\n%{http_code}" -X GET "$BASE_URL/admin/users" \
    -H "Authorization: Bearer $ADMIN_TOKEN")
http_code=$(echo "$response" | tail -n1)
print_result $([ "$http_code" = "200" ] && echo 0 || echo 1) "Admin: List users - Status: $http_code"

# Get specific user
response=$(curl -s -w "\n%{http_code}" -X GET "$BASE_URL/admin/users/$USER_ID" \
    -H "Authorization: Bearer $ADMIN_TOKEN")
http_code=$(echo "$response" | tail -n1)
print_result $([ "$http_code" = "200" ] && echo 0 || echo 1) "Admin: Get user details - Status: $http_code"

# Get system stats
response=$(curl -s -w "\n%{http_code}" -X GET "$BASE_URL/admin/stats" \
    -H "Authorization: Bearer $ADMIN_TOKEN")
http_code=$(echo "$response" | tail -n1)
body=$(echo "$response" | sed '$d')
print_result $([ "$http_code" = "200" ] && echo 0 || echo 1) "Admin: System stats - Status: $http_code"
echo "Response: $body"

# Test 19: Non-Admin Access to Admin Endpoints (Should Fail)
print_section "19. NON-ADMIN ACCESS (Should Fail)"
response=$(curl -s -w "\n%{http_code}" -X GET "$BASE_URL/admin/users" \
    -H "Authorization: Bearer $ACCESS_TOKEN")
http_code=$(echo "$response" | tail -n1)
print_result $([ "$http_code" = "403" ] && echo 0 || echo 1) "Non-admin access blocked - Status: $http_code"

# Test 20: Rate Limiting
print_section "20. RATE LIMITING TEST"
echo "Making 6 rapid login attempts (limit is 5)..."
for i in {1..6}; do
    response=$(curl -s -w "\n%{http_code}" -X POST "$BASE_URL/auth/login" \
        -H "Content-Type: application/json" \
        -d "{\"username\":\"ratelimit@example.com\",\"password\":\"wrongpassword\"}")
    http_code=$(echo "$response" | tail -n1)
    echo "Attempt $i: Status $http_code"
    sleep 0.1
done
print_result $([ "$http_code" = "429" ] && echo 0 || echo 1) "Rate limiting active"

# Test 21: Logout
print_section "21. LOGOUT"
response=$(curl -s -w "\n%{http_code}" -X POST "$BASE_URL/logout" \
    -H "Authorization: Bearer $ACCESS_TOKEN")
http_code=$(echo "$response" | tail -n1)
body=$(echo "$response" | sed '$d')
print_result $([ "$http_code" = "200" ] && echo 0 || echo 1) "Logout - Status: $http_code"
echo "Response: $body"

# Test 22: CORS Headers
print_section "22. CORS HEADERS TEST"
response=$(curl -s -I -X OPTIONS "$BASE_URL/auth/login" \
    -H "Origin: http://localhost:3000" \
    -H "Access-Control-Request-Method: POST")
print_result $(echo "$response" | grep -q "access-control-allow-origin" && echo 0 || echo 1) "CORS headers present"
echo "$response" | grep -i "access-control"

# Summary
print_section "TEST SUMMARY"
echo -e "${GREEN}✅ Testing completed!${NC}"
echo -e "${YELLOW}Note: Some tests like email verification require manual token retrieval from server logs.${NC}"
echo -e "${YELLOW}Check server logs for email verification and password reset tokens.${NC}"