#!/bin/bash

# Create .env.example
cat > .env.example << 'EOF'
# Database
DB_HOST=localhost
DB_PORT=5432
DB_USERNAME=postgres
DB_PASSWORD=postgres
DB_DATABASE_APPLICATIONS=applications_db
DB_DATABASE_UNDERWRITING=underwriting_db
DB_DATABASE_NOTIFICATIONS=notifications_db

# Redis
REDIS_HOST=localhost
REDIS_PORT=6379

# Application Ports
APPLICATIONS_SERVICE_PORT=3000
UNDERWRITING_SERVICE_PORT=3001
NOTIFICATIONS_SERVICE_PORT=3002

# Environment
NODE_ENV=development

# Logging
LOG_LEVEL=debug
EOF

# Create docker/init-dbs.sql
cat > docker/init-dbs.sql << 'EOF'
CREATE DATABASE applications_db;
CREATE DATABASE underwriting_db;
CREATE DATABASE notifications_db;
EOF

echo "Basic config files created!"