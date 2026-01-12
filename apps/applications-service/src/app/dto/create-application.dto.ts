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
