# Mini Loan Origination Platform

Production-style Nx monorepo with NestJS microservices.

## Architecture

- **applications-service** (port 3000): Loan applications
- **underwriting-service** (port 3001): Decision engine  
- **notifications-service** (port 3002): Notifications

## Quick Start
```bash
# Start everything
docker-compose up

# Access Swagger docs:
# http://localhost:3000/api - Applications
# http://localhost:3001/api - Underwriting
# http://localhost:3002/api - Notifications
```

## Test the API
```bash
# Create application
curl -X POST http://localhost:3000/applications \
  -H "Content-Type: application/json" \
  -d '{
    "firstName": "John",
    "lastName": "Doe",
    "email": "john@example.com",
    "annualIncome": 75000,
    "debtAmount": 5000,
    "creditScore": 720,
    "loanAmount": 25000
  }'

# Get application (use ID from above)
curl http://localhost:3000/applications/{id}

# Submit application
curl -X POST http://localhost:3000/applications/{id}/submit \
  -H "Idempotency-Key: unique-key-123"

# Check notifications
curl http://localhost:3002/notifications?applicationId={id}
```

## Tech Stack

- Nx + NestJS + TypeScript
- PostgreSQL + TypeORM
- Redis + BullMQ
- Docker Compose
