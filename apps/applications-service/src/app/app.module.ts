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
