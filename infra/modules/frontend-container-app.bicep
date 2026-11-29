targetScope = 'resourceGroup'

@description('Azure region')
param location string

@description('Frontend Container App name')
param containerAppName string

@description('Container Apps Environment resource ID')
param containerAppsEnvironmentId string

@description('Azure Container Registry login server')
param containerRegistryLoginServer string

@description('Frontend container image, including repository and tag')
param containerImage string

@description('User-assigned managed identity resource ID used to pull images from ACR')
param identityId string

@description('Backend base URL used by the NGINX reverse proxy')
param backendUrl string

resource app 'Microsoft.App/containerApps@2026-07-01' = {
  name: containerAppName
  location: location

  identity: {
    type: 'UserAssigned'
    userAssignedIdentities: {
      '${identityId}': {}
    }
  }

  properties: {
    environmentId: containerAppsEnvironmentId

    configuration: {
      activeRevisionsMode: 'Single'

      registries: [
        {
          server: containerRegistryLoginServer
          identity: identityId
        }
      ]

      ingress: {
        external: true
        targetPort: 8080
        transport: 'http'
        allowInsecure: false
      }
    }

    template: {
      containers: [
        {
          name: 'frontend'
          image: '${containerRegistryLoginServer}/${containerImage}'

          env: [
            {
              name: 'BACKEND_URL'
              value: backendUrl
            }
          ]

          resources: {
            cpu: json('0.25')
            memory: '0.5Gi'
          }
        }
      ]

      scale: {
        minReplicas: 0
        maxReplicas: 1
      }
    }
  }
}

output containerAppId string = app.id
output fqdn string = app.properties.configuration.ingress.fqdn
output image string = app.properties.template.containers[0].image
