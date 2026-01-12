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
