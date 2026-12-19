#!/bin/bash

# TripThread Environment Switcher
# Usage: ./scripts/switch_env.sh [local|network|staging|production]

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
MOBILE_ENV_FILE="$PROJECT_DIR/.env"
BACKEND_PROJECT_DIR="$(dirname "$PROJECT_DIR")"
BACKEND_ENV_FILE="$BACKEND_PROJECT_DIR/.env"

# Default to local if no argument provided
ENVIRONMENT=${1:-local}

echo "🔄 Switching TripThread environment to: $ENVIRONMENT"

# Function to update or add a variable in .env file
update_env_var() {
    local file="$1"
    local key="$2"
    local value="$3"
    
    # Create file if it doesn't exist
    if [ ! -f "$file" ]; then
        touch "$file"
    fi
    
    # Check if the variable exists in the file
    if grep -q "^${key}=" "$file"; then
        # Update existing variable
        sed -i.bak "s|^${key}=.*|${key}=${value}|" "$file"
        rm -f "${file}.bak"
    else
        # Add new variable
        echo "${key}=${value}" >> "$file"
    fi
}

case $ENVIRONMENT in
  "local")
    # Update mobile .env - only API_BASE_URL and ENVIRONMENT
    update_env_var "$MOBILE_ENV_FILE" "API_BASE_URL" "http://localhost:3000/api"
    update_env_var "$MOBILE_ENV_FILE" "ENVIRONMENT" "development"
    
    # Update backend .env - only server and CORS related variables
    update_env_var "$BACKEND_ENV_FILE" "NEXT_PUBLIC_API_BASE_URL" "http://localhost:3000/api"
    update_env_var "$BACKEND_ENV_FILE" "API_BASE_URL" "http://localhost:3000/api"
    update_env_var "$BACKEND_ENV_FILE" "NODE_ENV" "development"
    update_env_var "$BACKEND_ENV_FILE" "ALLOWED_ORIGINS" "http://localhost:3000,http://localhost:3001,http://127.0.0.1:3000,http://127.0.0.1:3001"
    update_env_var "$BACKEND_ENV_FILE" "APP_RESET_WEB_URL" "http://$IP_ADDRESS:3000/forgot-password"

    echo "✅ Switched to local environment (API + WebSocket: npm run dev → http://localhost:3000). Android emulator: use http://10.0.2.2:3000/api in mobile/.env"
    ;;
    
  "network")
    read -p "Enter your local IP address: " IP_ADDRESS
    
    # Update mobile .env - only API_BASE_URL and ENVIRONMENT (physical device → host npm run dev on 3000)
    update_env_var "$MOBILE_ENV_FILE" "API_BASE_URL" "http://$IP_ADDRESS:3000/api"
    update_env_var "$MOBILE_ENV_FILE" "ENVIRONMENT" "development"
    
    # Update backend .env - only server and CORS related variables
    update_env_var "$BACKEND_ENV_FILE" "NEXT_PUBLIC_API_BASE_URL" "http://$IP_ADDRESS:3000/api"
    update_env_var "$BACKEND_ENV_FILE" "API_BASE_URL" "http://$IP_ADDRESS:3000/api"
    update_env_var "$BACKEND_ENV_FILE" "NODE_ENV" "development"
    update_env_var "$BACKEND_ENV_FILE" "ALLOWED_ORIGINS" "http://$IP_ADDRESS:3000,http://$IP_ADDRESS:3001,http://localhost:3000,http://localhost:3001,http://127.0.0.1:3000,http://127.0.0.1:3001"
    update_env_var "$BACKEND_ENV_FILE" "APP_RESET_WEB_URL" "http://$IP_ADDRESS:3000/forgot-password"

    echo "✅ Switched to network environment ($IP_ADDRESS:3000 — same port for REST + WebSocket)"
    ;;
    
  "staging")
    # Update mobile .env - only API_BASE_URL and ENVIRONMENT
    update_env_var "$MOBILE_ENV_FILE" "API_BASE_URL" "https://staging-api.tripthread.com/api"
    update_env_var "$MOBILE_ENV_FILE" "ENVIRONMENT" "staging"
    
    # Update backend .env - only server and CORS related variables
    update_env_var "$BACKEND_ENV_FILE" "NEXT_PUBLIC_API_BASE_URL" "https://staging-api.tripthread.com/api"
    update_env_var "$BACKEND_ENV_FILE" "API_BASE_URL" "https://staging-api.tripthread.com/api"
    update_env_var "$BACKEND_ENV_FILE" "NODE_ENV" "staging"
    update_env_var "$BACKEND_ENV_FILE" "ALLOWED_ORIGINS" "https://staging.tripthread.com,https://staging-api.tripthread.com"
    update_env_var "$BACKEND_ENV_FILE" "APP_RESET_WEB_URL" "http://$IP_ADDRESS:3000/forgot-password"

    echo "✅ Switched to staging environment"
    ;;
    
  "production")
    # Update mobile .env - production hosts
    update_env_var "$MOBILE_ENV_FILE" "API_BASE_URL" "https://tripthrd.com/api"
    update_env_var "$MOBILE_ENV_FILE" "SHARE_LINK_BASE_URL" "https://tripthrd.com"
    update_env_var "$MOBILE_ENV_FILE" "ENVIRONMENT" "production"
    
    # Update backend .env - only server and CORS related variables
    update_env_var "$BACKEND_ENV_FILE" "NEXT_PUBLIC_API_BASE_URL" "https://tripthrd.com/api"
    update_env_var "$BACKEND_ENV_FILE" "API_BASE_URL" "https://tripthrd.com/api"
    update_env_var "$BACKEND_ENV_FILE" "NODE_ENV" "production"
    update_env_var "$BACKEND_ENV_FILE" "ALLOWED_ORIGINS" "https://app.tripthrd.com,https://tripthrd.com,https://www.tripthrd.com"
    update_env_var "$BACKEND_ENV_FILE" "APP_RESET_WEB_URL" "https://tripthrd.com/forgot-password"

    echo "✅ Switched to production environment"
    ;;
    
  *)
    echo "❌ Invalid environment: $ENVIRONMENT"
    echo "Available options: local, network, staging, production"
    exit 1
    ;;
esac

echo ""
echo "📋 Mobile configuration (updated variables only):"
grep -E "^(API_BASE_URL|ENVIRONMENT)=" "$MOBILE_ENV_FILE" || echo "No matching variables found"
echo ""
echo "📋 Backend configuration (updated variables only):"
grep -E "^(NEXT_PUBLIC_API_BASE_URL|API_BASE_URL|NODE_ENV|ALLOWED_ORIGINS|APP_RESET_WEB_URL)=" "$BACKEND_ENV_FILE" || echo "No matching variables found"
echo ""
echo "🔄 Restart your Flutter app and Next.js server for changes to take effect"
