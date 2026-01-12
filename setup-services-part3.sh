#!/bin/bash

echo "Creating underwriting and notifications services..."

# ============================================
# UNDERWRITING SERVICE
# ============================================

cat > apps/underwriting-service/src/main.ts << 'EOF'
import { NestFactory } from '@nestjs/core';
import { ValidationPipe, Logger } from '@nestjs/common';
import { SwaggerModule, DocumentBuilder } from '@nestjs/swagger';
import { AppModule } from './app/app.module';
import {
  HttpExceptionFilter,
  LoggingInterceptor,
} from '@loan-platform/common';

async function bootstrap() {
  const logger = new Logger('Bootstrap');
  const app = await NestFactory.create(AppModule);

  app.useGlobalPipes(
    new ValidationPipe({
      whitelist: true,
      forbidNonWhitelisted: true,
      transform: true,
    }),
  );

  app.useGlobalFilters(new HttpExceptionFilter());
  app.useGlobalInterceptors(new LoggingInterceptor());

  const config = new DocumentBuilder()
    .setTitle('Underwriting Service')
    .setDescription('Loan underwriting and decision API')
    .setVersion('1.0')
    .addTag('underwriting')
    .build();
  const document = SwaggerModule.createDocument(app, config);
  SwaggerModule.setup('api', app, document);

  const port = process.env.UNDERWRITING_SERVICE_PORT || 3001;
  await app.listen(port);
  logger.log(`Underwriting Service running on port ${port}`);
}

bootstrap();
EOF

cat > apps/underwriting-service/src/app/app.module.ts << 'EOF'
import { Module, MiddlewareConsumer, NestModule } from '@nestjs/common';
import { ConfigModule, ConfigService } from '@nestjs/config';
import { TypeOrmModule } from '@nestjs/typeorm';
import { BullModule } from '@nestjs/bull';
import { HealthController } from './controllers/health.controller';
import { UnderwritingService } from './services/underwriting.service';
import { RulesEngineService } from './services/rules-engine.service';
import { DecisionRepository } from './repositories/decision.repository';
import { UnderwritingDecision } from './entities/underwriting-decision.entity';
import { ApplicationSubmittedConsumer } from './consumers/application-submitted.consumer';
import { CorrelationIdMiddleware } from '@loan-platform/common';

@Module({
  imports: [
    ConfigModule.forRoot({
      isGlobal: true,
    }),
    TypeOrmModule.forRootAsync({
      imports: [ConfigModule],
      inject: [ConfigService],
      useFactory: (config: ConfigService) => ({
        type: 'postgres',
        host: config.get('DB_HOST'),
        port: config.get('DB_PORT'),
        username: config.get('DB_USERNAME'),
        password: config.get('DB_PASSWORD'),
        database: config.get('DB_DATABASE_UNDERWRITING'),
        entities: [UnderwritingDecision],
        synchronize: false,
      }),
    }),
    TypeOrmModule.forFeature([UnderwritingDecision]),
    BullModule.forRootAsync({
      imports: [ConfigModule],
      inject: [ConfigService],
      useFactory: (config: ConfigService) => ({
        redis: {
          host: config.get('REDIS_HOST'),
          port: config.get('REDIS_PORT'),
        },
      }),
    }),
    BullModule.registerQueue(
      { name: 'applications' },
      { name: 'underwriting' },
    ),
  ],
  controllers: [HealthController],
  providers: [
    UnderwritingService,
    RulesEngineService,
    DecisionRepository,
    ApplicationSubmittedConsumer,
  ],
})
export class AppModule implements NestModule {
  configure(consumer: MiddlewareConsumer) {
    consumer.apply(CorrelationIdMiddleware).forRoutes('*');
  }
}
EOF

cat > apps/underwriting-service/src/app/entities/underwriting-decision.entity.ts << 'EOF'
import {
  Entity,
  PrimaryGeneratedColumn,
  Column,
  CreateDateColumn,
  UpdateDateColumn,
} from 'typeorm';
import { DecisionStatus } from '@loan-platform/domain';

@Entity('underwriting_decisions')
export class UnderwritingDecision {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ type: 'uuid' })
  applicationId: string;

  @Column({ type: 'varchar', length: 50 })
  decision: DecisionStatus;

  @Column({ type: 'text' })
  reason: string;

  @Column({ type: 'decimal', precision: 5, scale: 2, nullable: true })
  debtToIncomeRatio: number;

  @Column({ type: 'int', nullable: true })
  creditScore: number;

  @CreateDateColumn()
  createdAt: Date;

  @UpdateDateColumn()
  updatedAt: Date;
}
EOF

cat > apps/underwriting-service/src/app/repositories/decision.repository.ts << 'EOF'
import { Injectable } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { UnderwritingDecision } from '../entities/underwriting-decision.entity';

@Injectable()
export class DecisionRepository {
  constructor(
    @InjectRepository(UnderwritingDecision)
    private readonly repository: Repository<UnderwritingDecision>,
  ) {}

  async create(decision: Partial<UnderwritingDecision>): Promise<UnderwritingDecision> {
    const entity = this.repository.create(decision);
    return this.repository.save(entity);
  }

  async findByApplicationId(applicationId: string): Promise<UnderwritingDecision | null> {
    return this.repository.findOne({ where: { applicationId } });
  }
}
EOF

cat > apps/underwriting-service/src/app/services/rules-engine.service.ts << 'EOF'
import { Injectable } from '@nestjs/common';
import { DecisionStatus } from '@loan-platform/domain';

export interface UnderwritingInput {
  income: number;
  debtAmount: number;
  creditScore: number;
  loanAmount: number;
}

export interface UnderwritingResult {
  decision: DecisionStatus;
  reason: string;
  debtToIncomeRatio: number;
}

@Injectable()
export class RulesEngineService {
  evaluate(input: UnderwritingInput): UnderwritingResult {
    const debtToIncomeRatio = ((input.debtAmount + input.loanAmount / 5) / input.income) * 100;

    if (input.creditScore < 600) {
      return {
        decision: DecisionStatus.REJECTED,
        reason: 'Credit score below minimum threshold (600)',
        debtToIncomeRatio,
      };
    }

    if (debtToIncomeRatio > 43) {
      return {
        decision: DecisionStatus.REJECTED,
        reason: `Debt-to-income ratio too high (${debtToIncomeRatio.toFixed(2)}% > 43%)`,
        debtToIncomeRatio,
      };
    }

    if (input.creditScore < 650 || debtToIncomeRatio > 38) {
      return {
        decision: DecisionStatus.MANUAL_REVIEW,
        reason: 'Borderline credit or DTI - requires manual review',
        debtToIncomeRatio,
      };
    }

    return {
      decision: DecisionStatus.APPROVED,
      reason: 'All criteria met',
      debtToIncomeRatio,
    };
  }
}
EOF

cat > apps/underwriting-service/src/app/services/underwriting.service.ts << 'EOF'
import { Injectable, Logger } from '@nestjs/common';
import { InjectQueue } from '@nestjs/bull';
import { Queue } from 'bull';
import { RulesEngineService } from './rules-engine.service';
import { DecisionRepository } from '../repositories/decision.repository';
import { ApplicationSubmittedEvent, UnderwritingCompletedEvent } from '@loan-platform/events';

@Injectable()
export class UnderwritingService {
  private readonly logger = new Logger(UnderwritingService.name);

  constructor(
    private readonly rulesEngine: RulesEngineService,
    private readonly decisionRepository: DecisionRepository,
    @InjectQueue('underwriting') private readonly underwritingQueue: Queue,
  ) {}

  async processApplication(event: ApplicationSubmittedEvent): Promise<void> {
    this.logger.log(
      `Processing application ${event.applicationId} with correlation ${event.correlationId}`,
    );

    const existing = await this.decisionRepository.findByApplicationId(
      event.applicationId,
    );
    if (existing) {
      this.logger.warn(`Application ${event.applicationId} already processed`);
      return;
    }

    const result = this.rulesEngine.evaluate({
      income: event.income,
      debtAmount: event.debtAmount,
      creditScore: event.creditScore,
      loanAmount: event.loanAmount,
    });

    await this.decisionRepository.create({
      applicationId: event.applicationId,
      decision: result.decision,
      reason: result.reason,
      debtToIncomeRatio: result.debtToIncomeRatio,
      creditScore: event.creditScore,
    });

    const completedEvent = new UnderwritingCompletedEvent(
      event.applicationId,
      result.decision,
      result.reason,
      event.correlationId,
    );

    await this.underwritingQueue.add('underwriting-completed', completedEvent);

    this.logger.log(
      `Completed underwriting for ${event.applicationId}: ${result.decision}`,
    );
  }
}
EOF

cat > apps/underwriting-service/src/app/consumers/application-submitted.consumer.ts << 'EOF'
import { Processor, Process } from '@nestjs/bull';
import { Job } from 'bull';
import { Logger } from '@nestjs/common';
import { UnderwritingService } from '../services/underwriting.service';
import { ApplicationSubmittedEvent } from '@loan-platform/events';

@Processor('applications')
export class ApplicationSubmittedConsumer {
  private readonly logger = new Logger(ApplicationSubmittedConsumer.name);

  constructor(private readonly underwritingService: UnderwritingService) {}

  @Process('application-submitted')
  async handleApplicationSubmitted(job: Job<ApplicationSubmittedEvent>) {
    this.logger.log(`Processing job ${job.id} for application ${job.data.applicationId}`);
    
    try {
      await this.underwritingService.processApplication(job.data);
      this.logger.log(`Completed job ${job.id}`);
    } catch (error) {
      this.logger.error(`Failed to process job ${job.id}:`, error);
      throw error;
    }
  }
}
EOF

cat > apps/underwriting-service/src/app/controllers/health.controller.ts << 'EOF'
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
      service: 'underwriting-service',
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
      service: 'underwriting-service',
    };
  }

  @Get('live')
  @ApiOperation({ summary: 'Liveness check' })
  async live() {
    return {
      alive: true,
      service: 'underwriting-service',
    };
  }
}
EOF

# ============================================
# NOTIFICATIONS SERVICE
# ============================================

cat > apps/notifications-service/src/main.ts << 'EOF'
import { NestFactory } from '@nestjs/core';
import { ValidationPipe, Logger } from '@nestjs/common';
import { SwaggerModule, DocumentBuilder } from '@nestjs/swagger';
import { AppModule } from './app/app.module';
import {
  HttpExceptionFilter,
  LoggingInterceptor,
} from '@loan-platform/common';

async function bootstrap() {
  const logger = new Logger('Bootstrap');
  const app = await NestFactory.create(AppModule);

  app.useGlobalPipes(
    new ValidationPipe({
      whitelist: true,
      forbidNonWhitelisted: true,
      transform: true,
    }),
  );

  app.useGlobalFilters(new HttpExceptionFilter());
  app.useGlobalInterceptors(new LoggingInterceptor());

  const config = new DocumentBuilder()
    .setTitle('Notifications Service')
    .setDescription('Notification management API')
    .setVersion('1.0')
    .addTag('notifications')
    .build();
  const document = SwaggerModule.createDocument(app, config);
  SwaggerModule.setup('api', app, document);

  const port = process.env.NOTIFICATIONS_SERVICE_PORT || 3002;
  await app.listen(port);
  logger.log(`Notifications Service running on port ${port}`);
}

bootstrap();
EOF

cat > apps/notifications-service/src/app/app.module.ts << 'EOF'
import { Module, MiddlewareConsumer, NestModule } from '@nestjs/common';
import { ConfigModule, ConfigService } from '@nestjs/config';
import { TypeOrmModule } from '@nestjs/typeorm';
import { BullModule } from '@nestjs/bull';
import { NotificationsController } from './controllers/notifications.controller';
import { HealthController } from './controllers/health.controller';
import { NotificationsService } from './services/notifications.service';
import { NotificationRepository } from './repositories/notification.repository';
import { Notification } from './entities/notification.entity';
import { UnderwritingCompletedConsumer } from './consumers/underwriting-completed.consumer';
import { CorrelationIdMiddleware } from '@loan-platform/common';

@Module({
  imports: [
    ConfigModule.forRoot({
      isGlobal: true,
    }),
    TypeOrmModule.forRootAsync({
      imports: [ConfigModule],
      inject: [ConfigService],
      useFactory: (config: ConfigService) => ({
        type: 'postgres',
        host: config.get('DB_HOST'),
        port: config.get('DB_PORT'),
        username: config.get('DB_USERNAME'),
        password: config.get('DB_PASSWORD'),
        database: config.get('DB_DATABASE_NOTIFICATIONS'),
        entities: [Notification],
        synchronize: false,
      }),
    }),
    TypeOrmModule.forFeature([Notification]),
    BullModule.forRootAsync({
      imports: [ConfigModule],
      inject: [ConfigService],
      useFactory: (config: ConfigService) => ({
        redis: {
          host: config.get('REDIS_HOST'),
          port: config.get('REDIS_PORT'),
        },
      }),
    }),
    BullModule.registerQueue({
      name: 'underwriting',
    }),
  ],
  controllers: [NotificationsController, HealthController],
  providers: [
    NotificationsService,
    NotificationRepository,
    UnderwritingCompletedConsumer,
  ],
})
export class AppModule implements NestModule {
  configure(consumer: MiddlewareConsumer) {
    consumer.apply(CorrelationIdMiddleware).forRoutes('*');
  }
}
EOF

cat > apps/notifications-service/src/app/entities/notification.entity.ts << 'EOF'
import {
  Entity,
  PrimaryGeneratedColumn,
  Column,
  CreateDateColumn,
  UpdateDateColumn,
} from 'typeorm';
import { DecisionStatus } from '@loan-platform/domain';

@Entity('notifications')
export class Notification {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ type: 'uuid' })
  applicationId: string;

  @Column({ type: 'varchar', length: 50 })
  decision: DecisionStatus;

  @Column({ type: 'text' })
  message: string;

  @Column({ type: 'boolean', default: false })
  read: boolean;

  @CreateDateColumn()
  createdAt: Date;

  @UpdateDateColumn()
  updatedAt: Date;
}
EOF

cat > apps/notifications-service/src/app/repositories/notification.repository.ts << 'EOF'
import { Injectable } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { Notification } from '../entities/notification.entity';

@Injectable()
export class NotificationRepository {
  constructor(
    @InjectRepository(Notification)
    private readonly repository: Repository<Notification>,
  ) {}

  async create(notification: Partial<Notification>): Promise<Notification> {
    const entity = this.repository.create(notification);
    return this.repository.save(entity);
  }

  async findByApplicationId(applicationId: string): Promise<Notification[]> {
    return this.repository.find({ where: { applicationId } });
  }

  async findAll(): Promise<Notification[]> {
    return this.repository.find();
  }
}
EOF

cat > apps/notifications-service/src/app/services/notifications.service.ts << 'EOF'
import { Injectable, Logger } from '@nestjs/common';
import { NotificationRepository } from '../repositories/notification.repository';
import { UnderwritingCompletedEvent } from '@loan-platform/events';
import { DecisionStatus } from '@loan-platform/domain';

@Injectable()
export class NotificationsService {
  private readonly logger = new Logger(NotificationsService.name);

  constructor(private readonly notificationRepository: NotificationRepository) {}

  async createNotification(event: UnderwritingCompletedEvent): Promise<void> {
    this.logger.log(
      `Creating notification for application ${event.applicationId} with correlation ${event.correlationId}`,
    );

    const message = this.buildMessage(event.decision, event.reason);

    await this.notificationRepository.create({
      applicationId: event.applicationId,
      decision: event.decision,
      message,
    });

    this.logger.log(`Notification created for application ${event.applicationId}`);
  }

  async getNotificationsByApplicationId(applicationId: string) {
    return this.notificationRepository.findByApplicationId(applicationId);
  }

  async getAllNotifications() {
    return this.notificationRepository.findAll();
  }

  private buildMessage(decision: DecisionStatus, reason: string): string {
    switch (decision) {
      case DecisionStatus.APPROVED:
        return `Congratulations! Your loan application has been approved. ${reason}`;
      case DecisionStatus.REJECTED:
        return `Unfortunately, your loan application has been rejected. Reason: ${reason}`;
      case DecisionStatus.MANUAL_REVIEW:
        return `Your loan application requires additional review. ${reason}. We'll contact you shortly.`;
      default:
        return `Your loan application status has been updated: ${reason}`;
    }
  }
}
EOF

cat > apps/notifications-service/src/app/consumers/underwriting-completed.consumer.ts << 'EOF'
import { Processor, Process } from '@nestjs/bull';
import { Job } from 'bull';
import { Logger } from '@nestjs/common';
import { NotificationsService } from '../services/notifications.service';
import { UnderwritingCompletedEvent } from '@loan-platform/events';

@Processor('underwriting')
export class UnderwritingCompletedConsumer {
  private readonly logger = new Logger(UnderwritingCompletedConsumer.name);

  constructor(private readonly notificationsService: NotificationsService) {}

  @Process('underwriting-completed')
  async handleUnderwritingCompleted(job: Job<UnderwritingCompletedEvent>) {
    this.logger.log(`Processing job ${job.id} for application ${job.data.applicationId}`);
    
    try {
      await this.notificationsService.createNotification(job.data);
      this.logger.log(`Completed job ${job.id}`);
    } catch (error) {
      this.logger.error(`Failed to process job ${job.id}:`, error);
      throw error;
    }
  }
}
EOF

cat > apps/notifications-service/src/app/controllers/notifications.controller.ts << 'EOF'
import { Controller, Get, Query, Logger } from '@nestjs/common';
import { ApiTags, ApiOperation, ApiQuery, ApiResponse } from '@nestjs/swagger';
import { NotificationsService } from '../services/notifications.service';

@ApiTags('notifications')
@Controller('notifications')
export class NotificationsController {
  private readonly logger = new Logger(NotificationsController.name);

  constructor(private readonly notificationsService: NotificationsService) {}

  @Get()
  @ApiOperation({ summary: 'Get notifications' })
  @ApiQuery({ name: 'applicationId', required: false })
  @ApiResponse({ status: 200, description: 'Notifications retrieved' })
  async getNotifications(@Query('applicationId') applicationId?: string) {
    if (applicationId) {
      return this.notificationsService.getNotificationsByApplicationId(applicationId);
    }
    return this.notificationsService.getAllNotifications();
  }
}
EOF

cat > apps/notifications-service/src/app/controllers/health.controller.ts << 'EOF'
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
EOF

echo "✅ Underwriting service created!"
echo "✅ Notifications service created!"
echo "All service files complete!"
