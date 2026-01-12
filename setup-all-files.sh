#!/bin/bash

echo "Creating all project files..."

# ============================================
# ROOT FILES
# ============================================

cat > .env.example << 'EOF'
DB_HOST=localhost
DB_PORT=5432
DB_USERNAME=postgres
DB_PASSWORD=postgres
DB_DATABASE_APPLICATIONS=applications_db
DB_DATABASE_UNDERWRITING=underwriting_db
DB_DATABASE_NOTIFICATIONS=notifications_db
REDIS_HOST=localhost
REDIS_PORT=6379
APPLICATIONS_SERVICE_PORT=3000
UNDERWRITING_SERVICE_PORT=3001
NOTIFICATIONS_SERVICE_PORT=3002
NODE_ENV=development
LOG_LEVEL=debug
EOF

cat > docker/init-dbs.sql << 'EOF'
CREATE DATABASE applications_db;
CREATE DATABASE underwriting_db;
CREATE DATABASE notifications_db;
EOF

cat > docker/applications-service.Dockerfile << 'EOF'
FROM node:18-alpine
WORKDIR /app
COPY package*.json ./
COPY nx.json ./
COPY tsconfig*.json ./
RUN npm ci
COPY . .
RUN npx nx build applications-service --prod
EXPOSE 3000
CMD ["node", "dist/apps/applications-service/main.js"]
EOF

cat > docker/underwriting-service.Dockerfile << 'EOF'
FROM node:18-alpine
WORKDIR /app
COPY package*.json ./
COPY nx.json ./
COPY tsconfig*.json ./
RUN npm ci
COPY . .
RUN npx nx build underwriting-service --prod
EXPOSE 3001
CMD ["node", "dist/apps/underwriting-service/main.js"]
EOF

cat > docker/notifications-service.Dockerfile << 'EOF'
FROM node:18-alpine
WORKDIR /app
COPY package*.json ./
COPY nx.json ./
COPY tsconfig*.json ./
RUN npm ci
COPY . .
RUN npx nx build notifications-service --prod
EXPOSE 3002
CMD ["node", "dist/apps/notifications-service/main.js"]
EOF

# ============================================
# SHARED LIBRARIES
# ============================================

cat > libs/common/src/index.ts << 'EOF'
export * from './decorators/correlation-id.decorator';
export * from './middleware/correlation-id.middleware';
export * from './interceptors/logging.interceptor';
export * from './filters/http-exception.filter';
EOF

cat > libs/common/src/decorators/correlation-id.decorator.ts << 'EOF'
import { createParamDecorator, ExecutionContext } from '@nestjs/common';

export const CorrelationId = createParamDecorator(
  (data: unknown, ctx: ExecutionContext): string => {
    const request = ctx.switchToHttp().getRequest();
    return request.correlationId || 'no-correlation-id';
  },
);
EOF

cat > libs/common/src/middleware/correlation-id.middleware.ts << 'EOF'
import { Injectable, NestMiddleware } from '@nestjs/common';
import { Request, Response, NextFunction } from 'express';
import { v4 as uuidv4 } from 'uuid';

@Injectable()
export class CorrelationIdMiddleware implements NestMiddleware {
  use(req: Request, res: Response, next: NextFunction) {
    const correlationId = req.headers['x-correlation-id'] as string || uuidv4();
    req['correlationId'] = correlationId;
    res.setHeader('x-correlation-id', correlationId);
    next();
  }
}
EOF

cat > libs/common/src/interceptors/logging.interceptor.ts << 'EOF'
import {
  Injectable,
  NestInterceptor,
  ExecutionContext,
  CallHandler,
  Logger,
} from '@nestjs/common';
import { Observable } from 'rxjs';
import { tap } from 'rxjs/operators';

@Injectable()
export class LoggingInterceptor implements NestInterceptor {
  private readonly logger = new Logger('HTTP');

  intercept(context: ExecutionContext, next: CallHandler): Observable<any> {
    const request = context.switchToHttp().getRequest();
    const { method, url, correlationId } = request;
    const now = Date.now();

    return next.handle().pipe(
      tap(() => {
        const response = context.switchToHttp().getResponse();
        const delay = Date.now() - now;
        this.logger.log(
          JSON.stringify({
            method,
            url,
            statusCode: response.statusCode,
            correlationId,
            duration: `${delay}ms`,
          }),
        );
      }),
    );
  }
}
EOF

cat > libs/common/src/filters/http-exception.filter.ts << 'EOF'
import {
  ExceptionFilter,
  Catch,
  ArgumentsHost,
  HttpException,
  HttpStatus,
  Logger,
} from '@nestjs/common';
import { Request, Response } from 'express';

@Catch()
export class HttpExceptionFilter implements ExceptionFilter {
  private readonly logger = new Logger('ExceptionFilter');

  catch(exception: unknown, host: ArgumentsHost) {
    const ctx = host.switchToHttp();
    const response = ctx.getResponse<Response>();
    const request = ctx.getRequest<Request>();

    const status =
      exception instanceof HttpException
        ? exception.getStatus()
        : HttpStatus.INTERNAL_SERVER_ERROR;

    const message =
      exception instanceof HttpException
        ? exception.getResponse()
        : 'Internal server error';

    const correlationId = request['correlationId'] || 'no-correlation-id';

    this.logger.error(
      JSON.stringify({
        statusCode: status,
        timestamp: new Date().toISOString(),
        path: request.url,
        correlationId,
        error: exception instanceof Error ? exception.message : exception,
      }),
    );

    response.status(status).json({
      statusCode: status,
      timestamp: new Date().toISOString(),
      path: request.url,
      correlationId,
      message,
    });
  }
}
EOF

cat > libs/domain/src/index.ts << 'EOF'
export * from './enums/application-status.enum';
export * from './enums/decision-status.enum';
EOF

cat > libs/domain/src/enums/application-status.enum.ts << 'EOF'
export enum ApplicationStatus {
  DRAFT = 'DRAFT',
  SUBMITTED = 'SUBMITTED',
  UNDER_REVIEW = 'UNDER_REVIEW',
  APPROVED = 'APPROVED',
  REJECTED = 'REJECTED',
}
EOF

cat > libs/domain/src/enums/decision-status.enum.ts << 'EOF'
export enum DecisionStatus {
  APPROVED = 'APPROVED',
  REJECTED = 'REJECTED',
  MANUAL_REVIEW = 'MANUAL_REVIEW',
}
EOF

cat > libs/events/src/index.ts << 'EOF'
export * from './application-submitted.event';
export * from './underwriting-completed.event';
EOF

cat > libs/events/src/application-submitted.event.ts << 'EOF'
export class ApplicationSubmittedEvent {
  constructor(
    public readonly applicationId: string,
    public readonly applicantName: string,
    public readonly income: number,
    public readonly debtAmount: number,
    public readonly creditScore: number,
    public readonly loanAmount: number,
    public readonly correlationId: string,
  ) {}
}
EOF

cat > libs/events/src/underwriting-completed.event.ts << 'EOF'
import { DecisionStatus } from '@loan-platform/domain';

export class UnderwritingCompletedEvent {
  constructor(
    public readonly applicationId: string,
    public readonly decision: DecisionStatus,
    public readonly reason: string,
    public readonly correlationId: string,
  ) {}
}
EOF

echo "✅ Shared libraries created!"
echo "✅ All files created successfully!"
echo ""
echo "Next steps:"
echo "1. Copy .env.example to .env: cp .env.example .env"
echo "2. Install Docker Desktop for Mac if you haven't"
echo "3. Run: docker-compose up"
