#!/bin/bash

echo "Creating service files..."

# ============================================
# APPLICATIONS SERVICE
# ============================================

cat > apps/applications-service/src/main.ts << 'EOF'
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
    .setTitle('Applications Service')
    .setDescription('Loan application management API')
    .setVersion('1.0')
    .addTag('applications')
    .build();
  const document = SwaggerModule.createDocument(app, config);
  SwaggerModule.setup('api', app, document);

  const port = process.env.APPLICATIONS_SERVICE_PORT || 3000;
  await app.listen(port);
  logger.log(`Applications Service running on port ${port}`);
}

bootstrap();
EOF

cat > apps/applications-service/src/app/app.module.ts << 'EOF'
import { Module, MiddlewareConsumer, NestModule } from '@nestjs/common';
import { ConfigModule, ConfigService } from '@nestjs/config';
import { TypeOrmModule } from '@nestjs/typeorm';
import { BullModule } from '@nestjs/bull';
import { ApplicationsController } from './controllers/applications.controller';
import { HealthController } from './controllers/health.controller';
import { ApplicationsService } from './services/applications.service';
import { ApplicationRepository } from './repositories/application.repository';
import { Application } from './entities/application.entity';
import { Applicant } from './entities/applicant.entity';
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
        database: config.get('DB_DATABASE_APPLICATIONS'),
        entities: [Application, Applicant],
        synchronize: false,
      }),
    }),
    TypeOrmModule.forFeature([Application, Applicant]),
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
      name: 'applications',
    }),
  ],
  controllers: [ApplicationsController, HealthController],
  providers: [ApplicationsService, ApplicationRepository],
})
export class AppModule implements NestModule {
  configure(consumer: MiddlewareConsumer) {
    consumer.apply(CorrelationIdMiddleware).forRoutes('*');
  }
}
EOF

cat > apps/applications-service/src/app/entities/application.entity.ts << 'EOF'
import {
  Entity,
  PrimaryGeneratedColumn,
  Column,
  CreateDateColumn,
  UpdateDateColumn,
  OneToOne,
  JoinColumn,
} from 'typeorm';
import { ApplicationStatus } from '@loan-platform/domain';
import { Applicant } from './applicant.entity';

@Entity('applications')
export class Application {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ type: 'varchar', length: 255 })
  status: ApplicationStatus;

  @Column({ type: 'decimal', precision: 12, scale: 2 })
  loanAmount: number;

  @Column({ type: 'varchar', length: 100, nullable: true })
  idempotencyKey: string;

  @OneToOne(() => Applicant, { cascade: true, eager: true })
  @JoinColumn()
  applicant: Applicant;

  @CreateDateColumn()
  createdAt: Date;

  @UpdateDateColumn()
  updatedAt: Date;
}
EOF

cat > apps/applications-service/src/app/entities/applicant.entity.ts << 'EOF'
import {
  Entity,
  PrimaryGeneratedColumn,
  Column,
  CreateDateColumn,
  UpdateDateColumn,
} from 'typeorm';

@Entity('applicants')
export class Applicant {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Column({ type: 'varchar', length: 255 })
  firstName: string;

  @Column({ type: 'varchar', length: 255 })
  lastName: string;

  @Column({ type: 'varchar', length: 255 })
  email: string;

  @Column({ type: 'decimal', precision: 12, scale: 2 })
  annualIncome: number;

  @Column({ type: 'decimal', precision: 12, scale: 2 })
  debtAmount: number;

  @Column({ type: 'int' })
  creditScore: number;

  @CreateDateColumn()
  createdAt: Date;

  @UpdateDateColumn()
  updatedAt: Date;
}
EOF

cat > apps/applications-service/src/app/dto/create-application.dto.ts << 'EOF'
import { ApiProperty } from '@nestjs/swagger';
import {
  IsString,
  IsEmail,
  IsNumber,
  Min,
  Max,
  IsNotEmpty,
} from 'class-validator';

export class CreateApplicationDto {
  @ApiProperty({ example: 'John' })
  @IsString()
  @IsNotEmpty()
  firstName: string;

  @ApiProperty({ example: 'Doe' })
  @IsString()
  @IsNotEmpty()
  lastName: string;

  @ApiProperty({ example: 'john.doe@example.com' })
  @IsEmail()
  @IsNotEmpty()
  email: string;

  @ApiProperty({ example: 75000 })
  @IsNumber()
  @Min(0)
  annualIncome: number;

  @ApiProperty({ example: 5000 })
  @IsNumber()
  @Min(0)
  debtAmount: number;

  @ApiProperty({ example: 720, minimum: 300, maximum: 850 })
  @IsNumber()
  @Min(300)
  @Max(850)
  creditScore: number;

  @ApiProperty({ example: 25000 })
  @IsNumber()
  @Min(1000)
  loanAmount: number;
}
EOF

cat > apps/applications-service/src/app/repositories/application.repository.ts << 'EOF'
import { Injectable } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { Application } from '../entities/application.entity';

@Injectable()
export class ApplicationRepository {
  constructor(
    @InjectRepository(Application)
    private readonly repository: Repository<Application>,
  ) {}

  async create(application: Partial<Application>): Promise<Application> {
    const entity = this.repository.create(application);
    return this.repository.save(entity);
  }

  async findById(id: string): Promise<Application | null> {
    return this.repository.findOne({ where: { id } });
  }

  async findByIdempotencyKey(key: string): Promise<Application | null> {
    return this.repository.findOne({ where: { idempotencyKey: key } });
  }

  async save(application: Application): Promise<Application> {
    return this.repository.save(application);
  }
}
EOF

cat > apps/applications-service/src/app/services/applications.service.ts << 'EOF'
import { Injectable, NotFoundException, BadRequestException } from '@nestjs/common';
import { InjectQueue } from '@nestjs/bull';
import { Queue } from 'bull';
import { ApplicationRepository } from '../repositories/application.repository';
import { CreateApplicationDto } from '../dto/create-application.dto';
import { Application } from '../entities/application.entity';
import { Applicant } from '../entities/applicant.entity';
import { ApplicationStatus } from '@loan-platform/domain';
import { ApplicationSubmittedEvent } from '@loan-platform/events';

@Injectable()
export class ApplicationsService {
  constructor(
    private readonly applicationRepository: ApplicationRepository,
    @InjectQueue('applications') private readonly applicationsQueue: Queue,
  ) {}

  async createApplication(dto: CreateApplicationDto): Promise<Application> {
    const applicant = new Applicant();
    applicant.firstName = dto.firstName;
    applicant.lastName = dto.lastName;
    applicant.email = dto.email;
    applicant.annualIncome = dto.annualIncome;
    applicant.debtAmount = dto.debtAmount;
    applicant.creditScore = dto.creditScore;

    const application = await this.applicationRepository.create({
      status: ApplicationStatus.DRAFT,
      loanAmount: dto.loanAmount,
      applicant,
    });

    return application;
  }

  async getApplicationById(id: string): Promise<Application> {
    const application = await this.applicationRepository.findById(id);
    if (!application) {
      throw new NotFoundException(`Application with ID ${id} not found`);
    }
    return application;
  }

  async submitApplication(
    id: string,
    idempotencyKey: string,
    correlationId: string,
  ): Promise<Application> {
    if (idempotencyKey) {
      const existing = await this.applicationRepository.findByIdempotencyKey(
        idempotencyKey,
      );
      if (existing) {
        return existing;
      }
    }

    const application = await this.getApplicationById(id);

    if (application.status !== ApplicationStatus.DRAFT) {
      throw new BadRequestException(
        'Application has already been submitted',
      );
    }

    application.status = ApplicationStatus.SUBMITTED;
    if (idempotencyKey) {
      application.idempotencyKey = idempotencyKey;
    }

    const updated = await this.applicationRepository.save(application);

    const event = new ApplicationSubmittedEvent(
      updated.id,
      `${updated.applicant.firstName} ${updated.applicant.lastName}`,
      updated.applicant.annualIncome,
      updated.applicant.debtAmount,
      updated.applicant.creditScore,
      updated.loanAmount,
      correlationId,
    );

    await this.applicationsQueue.add('application-submitted', event);

    return updated;
  }
}
EOF

cat > apps/applications-service/src/app/controllers/applications.controller.ts << 'EOF'
import {
  Controller,
  Post,
  Get,
  Param,
  Body,
  Headers,
  Logger,
} from '@nestjs/common';
import { ApiTags, ApiOperation, ApiResponse, ApiHeader } from '@nestjs/swagger';
import { ApplicationsService } from '../services/applications.service';
import { CreateApplicationDto } from '../dto/create-application.dto';
import { CorrelationId } from '@loan-platform/common';

@ApiTags('applications')
@Controller('applications')
export class ApplicationsController {
  private readonly logger = new Logger(ApplicationsController.name);

  constructor(private readonly applicationsService: ApplicationsService) {}

  @Post()
  @ApiOperation({ summary: 'Create a new loan application' })
  @ApiResponse({ status: 201, description: 'Application created' })
  async createApplication(@Body() dto: CreateApplicationDto) {
    return this.applicationsService.createApplication(dto);
  }

  @Get(':id')
  @ApiOperation({ summary: 'Get application by ID' })
  @ApiResponse({ status: 200, description: 'Application found' })
  @ApiResponse({ status: 404, description: 'Application not found' })
  async getApplication(@Param('id') id: string) {
    return this.applicationsService.getApplicationById(id);
  }

  @Post(':id/submit')
  @ApiOperation({ summary: 'Submit application for underwriting' })
  @ApiHeader({ name: 'Idempotency-Key', required: false })
  @ApiResponse({ status: 200, description: 'Application submitted' })
  @ApiResponse({ status: 400, description: 'Application already submitted' })
  @ApiResponse({ status: 404, description: 'Application not found' })
  async submitApplication(
    @Param('id') id: string,
    @Headers('idempotency-key') idempotencyKey: string,
    @CorrelationId() correlationId: string,
  ) {
    this.logger.log(
      `Submitting application ${id} with correlation ${correlationId}`,
    );
    return this.applicationsService.submitApplication(
      id,
      idempotencyKey,
      correlationId,
    );
  }
}
EOF

cat > apps/applications-service/src/app/controllers/health.controller.ts << 'EOF'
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
      service: 'applications-service',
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
      service: 'applications-service',
    };
  }

  @Get('live')
  @ApiOperation({ summary: 'Liveness check' })
  async live() {
    return {
      alive: true,
      service: 'applications-service',
    };
  }
}
EOF

echo "✅ Applications service files created!"
echo "Script complete!"
