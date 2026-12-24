# Both providers sign in from the environment: the ARM_* and OIDC variables in CI, or a service
# principal the Azure CLI is signed in as. A person signed in to the Azure CLI cannot get the PIM
# permissions from Graph.
provider "azuread" {}

provider "msgraph" {}
