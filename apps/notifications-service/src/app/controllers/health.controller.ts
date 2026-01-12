import { Controller, Get } from '@nestjs/common';
import { ApiTags, ApiOperation } from '@nestjs/swagger';
import { InjectConnection } from '@nestjs/typeorm';
import { Connection } from 'typeorm';

@ApiTags('health')
@Controller('health')
export class HealthController {
  constructor(@InjectConnection() private readonly connection: Connection) {}

  @Get()
  @ApiOperation({ summary: 'Health check endpoint' })
  async check() {
    const isDbHealthy = this.connection.isInitialized;

    return {
      status: isDbHealthy ? 'healthy' : 'unhealthy',
      service: 'notifications-service',
      timestamp: new Date().toISOString(),
      checks: {
        database: isDbHealthy ? 'up' : 'down',
      },
    };
  }

  @Get('ready')
  @ApiOperation({ summary: 'Readiness check' })
  async ready() {
    const isReady = this.connection.isInitialized;
    return {
      ready: isReady,
      service: 'notifications-service',
    };
  }

  @Get('live')
  @ApiOperation({ summary: 'Liveness check' })
  async live() {
    return {
      alive: true,
      service: 'notifications-service',
    };
  }
}
