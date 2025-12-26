package com.example;

import com.example.config.EnvironmentConfig;
import com.example.stacks.NetworkStack;
import com.example.stacks.DatabaseStack;
import com.example.stacks.MessagingStack;
import com.example.stacks.NotificationStack;
import com.example.stacks.ApplicationStack;

import org.junit.jupiter.api.Test;
import software.amazon.awscdk.App;
import software.amazon.awscdk.assertions.Template;
import software.amazon.awscdk.Environment;
import software.amazon.awscdk.StackProps;

import java.util.Map;

import static org.junit.jupiter.api.Assertions.*;

/**
 * Tests unitarios para la infraestructura CDK de Ticketero.
 */
class TicketeroInfraTest {

    private final Environment testEnv = Environment.builder()
        .account("123456789012")
        .region("us-east-1")
        .build();

    @Test
    void testDevEnvironmentConfig() {
        EnvironmentConfig config = EnvironmentConfig.dev();
        
        assertEquals("dev", config.environmentName());
        assertEquals("10.0.0.0/16", config.vpcCidr());
        assertEquals(1, config.natGateways());
        assertEquals("db.t3.micro", config.dbInstanceClass());
        assertFalse(config.dbMultiAz());
        assertEquals("ticketero-dev", config.resourcePrefix());
    }

    @Test
    void testProdEnvironmentConfig() {
        EnvironmentConfig config = EnvironmentConfig.prod();
        
        assertEquals("prod", config.environmentName());
        assertEquals("10.1.0.0/16", config.vpcCidr());
        assertEquals(2, config.natGateways());
        assertEquals("db.t3.small", config.dbInstanceClass());
        assertTrue(config.dbMultiAz());
        assertEquals("ticketero-prod", config.resourcePrefix());
    }

    @Test
    void testNetworkStackCreatesVpcAndSecurityGroups() {
        App app = new App();
        EnvironmentConfig config = EnvironmentConfig.dev();
        
        NetworkStack stack = new NetworkStack(app, "TestNetworkStack", 
            StackProps.builder().env(testEnv).build(), config);
        
        Template template = Template.fromStack(stack);
        
        // Verificar VPC
        template.resourceCountIs("AWS::EC2::VPC", 1);
        template.hasResourceProperties("AWS::EC2::VPC", Map.of(
            "CidrBlock", "10.0.0.0/16"
        ));
        
        // Verificar subnets (2 públicas + 2 privadas)
        template.resourceCountIs("AWS::EC2::Subnet", 4);
        
        // Verificar NAT Gateway (1 para dev)
        template.resourceCountIs("AWS::EC2::NatGateway", 1);
        
        // Verificar Security Groups (4 grupos)
        template.resourceCountIs("AWS::EC2::SecurityGroup", 4);
        
        // Verificar Internet Gateway
        template.resourceCountIs("AWS::EC2::InternetGateway", 1);
    }

    @Test
    void testDatabaseStackCreatesRdsAndSecret() {
        App app = new App();
        EnvironmentConfig config = EnvironmentConfig.dev();
        
        NetworkStack networkStack = new NetworkStack(app, "TestNetworkStack", 
            StackProps.builder().env(testEnv).build(), config);
        
        DatabaseStack stack = new DatabaseStack(app, "TestDatabaseStack", 
            StackProps.builder().env(testEnv).build(), config, networkStack);
        
        Template template = Template.fromStack(stack);
        
        // Verificar RDS PostgreSQL
        template.resourceCountIs("AWS::RDS::DBInstance", 1);
        template.hasResourceProperties("AWS::RDS::DBInstance", Map.of(
            "Engine", "postgres",
            "DBName", "ticketero",
            "MultiAZ", false  // dev environment
        ));
        
        // Verificar Secret para credenciales
        template.resourceCountIs("AWS::SecretsManager::Secret", 1);
    }

    @Test
    void testProdHasHighAvailabilityFeatures() {
        // Test NAT Gateways
        App app1 = new App();
        EnvironmentConfig config = EnvironmentConfig.prod();
        
        NetworkStack networkStack = new NetworkStack(app1, "TestNetworkStack", 
            StackProps.builder().env(testEnv).build(), config);
        
        Template networkTemplate = Template.fromStack(networkStack);
        
        // Prod debe tener 2 NAT Gateways para HA
        networkTemplate.resourceCountIs("AWS::EC2::NatGateway", 2);
        
        // Test Multi-AZ con una nueva app
        App app2 = new App();
        NetworkStack networkStack2 = new NetworkStack(app2, "TestNetworkStack2", 
            StackProps.builder().env(testEnv).build(), config);
        
        DatabaseStack databaseStack = new DatabaseStack(app2, "TestDatabaseStack", 
            StackProps.builder().env(testEnv).build(), config, networkStack2);
        
        Template dbTemplate = Template.fromStack(databaseStack);
        
        // Prod debe tener Multi-AZ habilitado
        dbTemplate.hasResourceProperties("AWS::RDS::DBInstance", Map.of(
            "MultiAZ", true
        ));
    }

    @Test
    void testMessagingStackCreatesAmazonMq() {
        App app = new App();
        EnvironmentConfig config = EnvironmentConfig.dev();
        
        NetworkStack networkStack = new NetworkStack(app, "TestNetworkStack", 
            StackProps.builder().env(testEnv).build(), config);
        
        MessagingStack stack = new MessagingStack(app, "TestMessagingStack", 
            StackProps.builder().env(testEnv).build(), config, networkStack);
        
        Template template = Template.fromStack(stack);
        
        // Verificar Amazon MQ Broker
        template.resourceCountIs("AWS::AmazonMQ::Broker", 1);
        template.hasResourceProperties("AWS::AmazonMQ::Broker", Map.of(
            "EngineType", "RABBITMQ"
        ));
        
        // Verificar Secret para credenciales MQ
        template.resourceCountIs("AWS::SecretsManager::Secret", 1);
    }

    @Test
    void testNotificationStackCreatesSecrets() {
        App app = new App();
        EnvironmentConfig config = EnvironmentConfig.dev();
        
        NotificationStack stack = new NotificationStack(app, "TestNotificationStack", 
            StackProps.builder().env(testEnv).build(), config);
        
        Template template = Template.fromStack(stack);
        
        // Verificar Secret para Telegram
        template.resourceCountIs("AWS::SecretsManager::Secret", 1);
    }

    @Test
    void testApplicationStackCreatesEcsAndAlb() {
        App app = new App();
        EnvironmentConfig config = EnvironmentConfig.dev();
        
        NetworkStack networkStack = new NetworkStack(app, "TestNetworkStack", 
            StackProps.builder().env(testEnv).build(), config);
        
        DatabaseStack databaseStack = new DatabaseStack(app, "TestDatabaseStack", 
            StackProps.builder().env(testEnv).build(), config, networkStack);
        
        MessagingStack messagingStack = new MessagingStack(app, "TestMessagingStack", 
            StackProps.builder().env(testEnv).build(), config, networkStack);
        
        NotificationStack notificationStack = new NotificationStack(app, "TestNotificationStack", 
            StackProps.builder().env(testEnv).build(), config);
        
        ApplicationStack stack = new ApplicationStack(app, "TestApplicationStack", 
            StackProps.builder().env(testEnv).build(), config, 
            networkStack, databaseStack, messagingStack, notificationStack);
        
        Template template = Template.fromStack(stack);
        
        // Verificar ECS Cluster
        template.resourceCountIs("AWS::ECS::Cluster", 1);
        
        // Verificar ECS Service
        template.resourceCountIs("AWS::ECS::Service", 1);
        
        // Verificar Application Load Balancer
        template.resourceCountIs("AWS::ElasticLoadBalancingV2::LoadBalancer", 1);
        
        // Verificar Target Group
        template.resourceCountIs("AWS::ElasticLoadBalancingV2::TargetGroup", 1);
        
        // Verificar CloudWatch Log Group
        template.resourceCountIs("AWS::Logs::LogGroup", 1);
    }

    @Test
    void testStackOutputsAreCreated() {
        App app = new App();
        EnvironmentConfig config = EnvironmentConfig.dev();
        
        NetworkStack stack = new NetworkStack(app, "TestNetworkStack", 
            StackProps.builder().env(testEnv).build(), config);
        
        Template template = Template.fromStack(stack);
        
        // Verificar que se crean los outputs necesarios
        template.hasOutput("VpcId", Map.of(
            "Export", Map.of("Name", "ticketero-dev-vpc-id")
        ));
        
        template.hasOutput("VpcCidr", Map.of(
            "Export", Map.of("Name", "ticketero-dev-vpc-cidr")
        ));
    }
}