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
