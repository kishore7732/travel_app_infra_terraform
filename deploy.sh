#!/bin/bash
# deploy.sh - Terraform deployment script

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
TERRAFORM_VERSION="1.5.0"
AWS_REGION="eu-west-2"

# Function to print colored output
print_message() {
    local color=$1
    local message=$2
    echo -e "${color}${message}${NC}"
}

# Function to check prerequisites
check_prerequisites() {
    print_message $BLUE "Checking prerequisites..."
    
    # Check if AWS CLI is installed
    if ! command -v aws &> /dev/null; then
        print_message $RED "AWS CLI is not installed. Please install it first."
        exit 1
    fi
    
    # Check if Terraform is installed
    if ! command -v terraform &> /dev/null; then
        print_message $RED "Terraform is not installed. Please install it first."
        exit 1
    fi
    
    # Check AWS credentials
    if ! aws sts get-caller-identity &> /dev/null; then
        print_message $RED "AWS credentials not configured. Please run 'aws configure'."
        exit 1
    fi
    
    print_message $GREEN "Prerequisites check passed!"
}

# Function to initialize Terraform backend
init_backend() {
    local environment=$1
    print_message $BLUE "Initializing Terraform backend for ${environment}..."
    
    # Create S3 bucket for Terraform state (if it doesn't exist)
    local bucket_name="travel365-terraform-state-bucket"
    local dynamodb_table="travel365-terraform-locks"
    
    # Check if bucket exists
    if ! aws s3api head-bucket --bucket $bucket_name 2>/dev/null; then
        print_message $YELLOW "Creating S3 bucket for Terraform state..."
        aws s3api create-bucket \
            --bucket $bucket_name \
            --region $AWS_REGION \
            --create-bucket-configuration LocationConstraint=$AWS_REGION
        
        # Enable versioning
        aws s3api put-bucket-versioning \
            --bucket $bucket_name \
            --versioning-configuration Status=Enabled
        
        # Enable encryption
        aws s3api put-bucket-encryption \
            --bucket $bucket_name \
            --server-side-encryption-configuration '{
                "Rules": [
                    {
                        "ApplyServerSideEncryptionByDefault": {
                            "SSEAlgorithm": "AES256"
                        }
                    }
                ]
            }'
    fi
    
    # Check if DynamoDB table exists
    if ! aws dynamodb describe-table --table-name $dynamodb_table &> /dev/null; then
        print_message $YELLOW "Creating DynamoDB table for Terraform locks..."
        aws dynamodb create-table \
            --table-name $dynamodb_table \
            --attribute-definitions AttributeName=LockID,AttributeType=S \
            --key-schema AttributeName=LockID,KeyType=HASH \
            --provisioned-throughput ReadCapacityUnits=5,WriteCapacityUnits=5
        
        # Wait for table to be active
        aws dynamodb wait table-exists --table-name $dynamodb_table
    fi
    
    print_message $GREEN "Backend initialization completed!"
}

# Function to validate Terraform configuration
validate_terraform() {
    print_message $BLUE "Validating Terraform configuration..."
    terraform fmt -check -recursive
    terraform validate
    print_message $GREEN "Terraform validation passed!"
}

# Function to plan deployment
plan_deployment() {
    local environment=$1
    print_message $BLUE "Planning deployment for ${environment} environment..."
    
    terraform plan \
        -var-file="environments/${environment}.tfvars" \
        -out="${environment}.tfplan"
    
    print_message $GREEN "Terraform plan completed! Review the changes above."
    read -p "Do you want to continue with the deployment? (y/N): " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        print_message $YELLOW "Deployment cancelled."
        exit 0
    fi
}

# Function to apply deployment
apply_deployment() {
    local environment=$1
    print_message $BLUE "Applying deployment for ${environment} environment..."
    
    terraform apply "${environment}.tfplan"
    
    print_message $GREEN "Deployment completed successfully!"
}

# Function to destroy infrastructure
destroy_infrastructure() {
    local environment=$1
    print_message $RED "WARNING: This will destroy all infrastructure for ${environment} environment!"
    read -p "Are you absolutely sure? Type 'yes' to confirm: " -r
    if [[ $REPLY == "yes" ]]; then
        terraform destroy -var-file="environments/${environment}.tfvars"
        print_message $GREEN "Infrastructure destroyed."
    else
        print_message $YELLOW "Destroy cancelled."
    fi
}

# Function to show outputs
show_outputs() {
    print_message $BLUE "Terraform Outputs:"
    terraform output
}

# Function to show help
show_help() {
    echo "Usage: $0 [COMMAND] [ENVIRONMENT]"
    echo ""
    echo "Commands:"
    echo "  init      Initialize Terraform backend"
    echo "  plan      Plan deployment"
    echo "  apply     Apply deployment"
    echo "  destroy   Destroy infrastructure"
    echo "  output    Show outputs"
    echo "  validate  Validate configuration"
    echo ""
    echo "Environments:"
    echo "  dev       Development environment"
    echo "  staging   Staging environment"
    echo "  prod      Production environment"
    echo ""
    echo "Examples:"
    echo "  $0 plan dev"
    echo "  $0 apply prod"
    echo "  $0 destroy staging"
}

# Main script logic
main() {
    local command=$1
    local environment=$2
    
    # Check if command is provided
    if [[ -z $command ]]; then
        show_help
        exit 1
    fi
    
    # Check prerequisites for most commands
    if [[ $command != "help" ]]; then
        check_prerequisites
    fi
    
    case $command in
        "init")
            if [[ -z $environment ]]; then
                print_message $RED "Environment is required for init command"
                exit 1
            fi
            init_backend $environment
            terraform init
            ;;
        "validate")
            validate_terraform
            ;;
        "plan")
            if [[ -z $environment ]]; then
                print_message $RED "Environment is required for plan command"
                exit 1
            fi
            plan_deployment $environment
            ;;
        "apply")
            if [[ -z $environment ]]; then
                print_message $RED "Environment is required for apply command"
                exit 1
            fi
            if [[ ! -f "${environment}.tfplan" ]]; then
                print_message $RED "Plan file not found. Please run 'plan' command first."
                exit 1
            fi
            apply_deployment $environment
            ;;
        "destroy")
            if [[ -z $environment ]]; then
                print_message $RED "Environment is required for destroy command"
                exit 1
            fi
            destroy_infrastructure $environment
            ;;
        "output")
            show_outputs
            ;;
        "help"|"-h"|"--help")
            show_help
            ;;
        *)
            print_message $RED "Unknown command: $command"
            show_help
            exit 1
            ;;
    esac
}

# Run main function with all arguments
main "$@"

# ===========================================
# Makefile for easier command execution
# ===========================================

# Makefile
.PHONY: help init-dev init-staging init-prod plan-dev plan-staging plan-prod apply-dev apply-staging apply-prod destroy-dev destroy-staging destroy-prod validate output clean

# Default target
help:
	@echo "Travel365 Terraform Infrastructure"
	@echo ""
	@echo "Available targets:"
	@echo "  init-{env}      Initialize Terraform for environment"
	@echo "  plan-{env}      Plan deployment for environment"
	@echo "  apply-{env}     Apply deployment for environment"
	@echo "  destroy-{env}   Destroy infrastructure for environment"
	@echo "  validate        Validate Terraform configuration"
	@echo "  output          Show Terraform outputs"
	@echo "  clean           Clean temporary files"
	@echo ""
	@echo "Environments: dev, staging, prod"
	@echo ""
	@echo "Examples:"
	@echo "  make init-dev"
	@echo "  make plan-prod"
	@echo "  make apply-staging"

# Development environment
init-dev:
	./deploy.sh init dev

plan-dev:
	./deploy.sh plan dev

apply-dev:
	./deploy.sh apply dev

destroy-dev:
	./deploy.sh destroy dev

# Staging environment
init-staging:
	./deploy.sh init staging

plan-staging:
	./deploy.sh plan staging

apply-staging:
	./deploy.sh apply staging

destroy-staging:
	./deploy.sh destroy staging

# Production environment
init-prod:
	./deploy.sh init prod

plan-prod:
	./deploy.sh plan prod

apply-prod:
	./deploy.sh apply prod

destroy-prod:
	./deploy.sh destroy prod

# Common targets
validate:
	./deploy.sh validate

output:
	./deploy.sh output

clean:
	rm -f *.tfplan
	rm -f *.tfstate.backup
	rm -rf .terraform/
	rm -f terraform.tfstate

# Install dependencies (optional)
install-deps:
	@echo "Installing Terraform..."
	@if command -v brew >/dev/null 2>&1; then \
		brew install terraform; \
	elif command -v apt-get >/dev/null 2>&1; then \
		wget -O- https://apt.releases.hashicorp.com/gpg | gpg --dearmor | sudo tee /usr/share/keyrings/hashicorp-archive-keyring.gpg; \
		echo "deb [signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] https://apt.releases.hashicorp.com $(lsb_release -cs) main" | sudo tee /etc/apt/sources.list.d/hashicorp.list; \
		sudo apt update && sudo apt install terraform; \
	else \
		echo "Please install Terraform manually from https://www.terraform.io/downloads"; \
	fi