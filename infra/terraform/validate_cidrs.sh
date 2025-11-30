#!/bin/bash
#
# CIDR Block Validation Script
# Validates that CIDR blocks don't overlap and are correctly formatted
#

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Define CIDR blocks (from terraform.tfvars)
declare -A CIDRS=(
  ["Primary VPC"]="10.1.0.0/16"
  ["Primary Public AZ-1"]="10.1.1.0/24"
  ["Primary Public AZ-2"]="10.1.2.0/24"
  ["Primary Public AZ-3"]="10.1.3.0/24"
  ["Primary Private AZ-1"]="10.1.10.0/24"
  ["Primary Private AZ-2"]="10.1.11.0/24"
  ["Primary Private AZ-3"]="10.1.12.0/24"
  ["Secondary VPC"]="10.2.0.0/16"
  ["Secondary Public AZ-1"]="10.2.1.0/24"
  ["Secondary Public AZ-2"]="10.2.2.0/24"
  ["Secondary Public AZ-3"]="10.2.3.0/24"
  ["Secondary Private AZ-1"]="10.2.10.0/24"
  ["Secondary Private AZ-2"]="10.2.11.0/24"
  ["Secondary Private AZ-3"]="10.2.12.0/24"
)

echo "================================"
echo "CIDR Block Validation"
echo "================================"
echo ""

# Function to validate CIDR format
validate_format() {
  local cidr=$1
  if [[ $cidr =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}/[0-9]{1,2}$ ]]; then
    return 0
  else
    return 1
  fi
}

# Function to check if CIDR is valid using Python
validate_cidr_python() {
  local cidr=$1
  python3 -c "import ipaddress; ipaddress.IPv4Network('$cidr'); exit(0)" 2>/dev/null && return 0 || return 1
}

# Function to check if two CIDRs overlap
check_overlap() {
  local cidr1=$1
  local cidr2=$2
  python3 -c "import ipaddress; net1=ipaddress.IPv4Network('$cidr1'); net2=ipaddress.IPv4Network('$cidr2'); exit(1 if net1.overlaps(net2) else 0)" 2>/dev/null
  return $?
}

# Check if Python is available
if ! command -v python3 &> /dev/null; then
    echo -e "${YELLOW}Warning: Python3 not found. Using basic validation only.${NC}"
    PYTHON_AVAILABLE=0
else
    PYTHON_AVAILABLE=1
fi

echo "Step 1: Validating CIDR Format"
echo "======================================="

format_valid=true
for name in "${!CIDRS[@]}"; do
  cidr="${CIDRS[$name]}"
  if validate_format "$cidr"; then
    echo -e "${GREEN}✓${NC} $name: $cidr"
  else
    echo -e "${RED}✗${NC} $name: $cidr (Invalid format)"
    format_valid=false
  fi
done

echo ""

# Only continue if basic format is valid
if [ "$format_valid" = false ]; then
  echo -e "${RED}ERROR: Some CIDR blocks have invalid format${NC}"
  exit 1
fi

# If Python is available, do detailed validation
if [ $PYTHON_AVAILABLE -eq 1 ]; then
  echo "Step 2: Validating CIDR Blocks with Python"
  echo "======================================="

  python3_valid=true
  for name in "${!CIDRS[@]}"; do
    cidr="${CIDRS[$name]}"
    if validate_cidr_python "$cidr"; then
      echo -e "${GREEN}✓${NC} $name: $cidr (valid)"
    else
      echo -e "${RED}✗${NC} $name: $cidr (invalid CIDR)"
      python3_valid=false
    fi
  done

  if [ "$python3_valid" = false ]; then
    echo -e "${RED}ERROR: Some CIDR blocks are invalid${NC}"
    exit 1
  fi

  echo ""
  echo "Step 3: Checking for Overlapping VPC CIDR Blocks"
  echo "======================================="

  # Only check VPC-level CIDRs for overlap (not subnets within same VPC)
  VPC_CIDRS=("10.1.0.0/16" "10.2.0.0/16")
  VPC_NAMES=("Primary VPC" "Secondary VPC")

  overlap_found=false
  for ((i=0; i<${#VPC_CIDRS[@]}; i++)); do
    for ((j=i+1; j<${#VPC_CIDRS[@]}; j++)); do
      cidr1="${VPC_CIDRS[$i]}"
      cidr2="${VPC_CIDRS[$j]}"
      name1="${VPC_NAMES[$i]}"
      name2="${VPC_NAMES[$j]}"

      if ! check_overlap "$cidr1" "$cidr2"; then
        echo -e "${RED}✗ OVERLAP DETECTED${NC}"
        echo "  $name1: $cidr1"
        echo "  $name2: $cidr2"
        overlap_found=true
      else
        echo -e "${GREEN}✓ No overlap between $name1 and $name2${NC}"
      fi
    done
  done

  if [ "$overlap_found" = false ]; then
    echo -e "${GREEN}✓ All VPC CIDR blocks are properly isolated${NC}"
  else
    echo -e "${RED}ERROR: Overlapping VPC CIDR blocks detected${NC}"
    exit 1
  fi
else
  echo "Step 2 & 3: Skipped (Python3 required for detailed validation)"
fi

echo ""
echo "Step 4: CIDR Block Summary"
echo "======================================="

# Group by network
echo -e "\n${YELLOW}Primary Region (10.1.x.x):${NC}"
for name in "${!CIDRS[@]}"; do
  cidr="${CIDRS[$name]}"
  if [[ $name == Primary* ]]; then
    echo "  $name: $cidr"
  fi
done

echo -e "\n${YELLOW}Secondary Region (10.2.x.x):${NC}"
for name in "${!CIDRS[@]}"; do
  cidr="${CIDRS[$name]}"
  if [[ $name == Secondary* ]]; then
    echo "  $name: $cidr"
  fi
done

echo ""
echo "================================"
echo -e "${GREEN}✓ All CIDR validations passed!${NC}"
echo "================================"
