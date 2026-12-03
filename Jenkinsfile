pipeline {
    agent any
    
    environment {
        // Ansible configuration
        ANSIBLE_INVENTORY = 'ansible/inventory.ini'
        ANSIBLE_DEPLOY_PLAYBOOK = 'ansible/deploy.yml'
        ANSIBLE_SETUP_PLAYBOOK = 'ansible/setup.yml'
        ANSIBLE_MONITORING_PLAYBOOK = 'ansible/monitoring.yml'
        
        // Docker configuration
        DOCKER_BUILDKIT = '1'
        COMPOSE_DOCKER_CLI_BUILD = '1'
        
        // Application paths
        APP_DIR = '/opt/app'
    }

    parameters {
        booleanParam(
            name: 'RUN_SERVER_SETUP',
            defaultValue: false,
            description: 'Run ansible/setup.yml to install base packages and Docker on a fresh App EC2'
        )
        booleanParam(
            name: 'SETUP_MONITORING',
            defaultValue: false,
            description: 'Run ansible/monitoring.yml to install/update Nagios 4 Server and NRPE agent'
        )
        password(
            name: 'NAGIOS_ADMIN_PASSWORD',
            defaultValue: '',
            description: 'Optional: Password for Nagios Web UI user (nagiosadmin) when SETUP_MONITORING is checked'
        )
    }
    
    options {
        timeout(time: 30, unit: 'MINUTES')
        timestamps()
    }
    
    stages {
        stage('Checkout') {
            steps {
                script {
                    echo 'Checking out code from repository...'
                    checkout scm
                }
            }
        }
        
        stage('Validate') {
            steps {
                script {
                    echo 'Validating project structure...'
                    sh '''
                        echo "Checking required files..."
                        test -f docker-compose.yml || exit 1
                        test -f ansible/deploy.yml || exit 1
                        test -f ansible/inventory.ini || exit 1
                        test -f ansible/monitoring.yml || exit 1
                        echo "✓ All required files present"
                    '''
                }
            }
        }
        
        stage('Install Dependencies') {
            parallel {
                stage('Backend Dependencies') {
                    steps {
                        script {
                            echo 'Installing backend dependencies...'
                            dir('backend') {
                                sh '''
                                    if [ -f package.json ]; then
                                        npm ci --production=false
                                        echo "✓ Backend dependencies installed"
                                    else
                                        echo "⚠ No package.json found in backend"
                                    fi
                                '''
                            }
                        }
                    }
                }
                
                stage('Frontend Dependencies') {
                    steps {
                        script {
                            echo 'Installing frontend dependencies...'
                            dir('client') {
                                sh '''
                                    if [ -f package.json ]; then
                                        npm ci --production=false
                                        echo "✓ Frontend dependencies installed"
                                    else
                                        echo "⚠ No package.json found in client"
                                    fi
                                '''
                            }
                        }
                    }
                }
            }
        }
        
        stage('Lint & Test') {
            parallel {
                stage('Backend Lint') {
                    steps {
                        script {
                            echo 'Running backend linting...'
                            dir('backend') {
                                sh '''
                                    if [ -f package.json ] && grep -q "\"lint\"" package.json; then
                                        npm run lint || echo "⚠ Linting issues found (non-blocking)"
                                    else
                                        echo "⚠ No lint script found"
                                    fi
                                '''
                            }
                        }
                    }
                }
                
                stage('Frontend Lint') {
                    steps {
                        script {
                            echo 'Running frontend linting...'
                            dir('client') {
                                sh '''
                                    if [ -f package.json ] && grep -q "\"lint\"" package.json; then
                                        npm run lint || echo "⚠ Linting issues found (non-blocking)"
                                    else
                                        echo "⚠ No lint script found"
                                    fi
                                '''
                            }
                        }
                    }
                }
            }
        }
        stage('audit check') {
            parallel {
                stage('Frontend audit'){
                    steps {
                        script {
                            echo 'Running frontend Audit check'
                            dir('client') {
                                 sh '''
                                    npm audit --audit-level=high || echo "⚠ Frontend vulnerabilities found (non-blocking)"
                                '''
                            }
                        }
                    }
                }
                stage('Backend audit'){
                    steps {
                        script {
                            echo 'Running Backend Audit check'
                            dir('backend') {
                                 sh '''
                                    npm audit --audit-level=high || echo "⚠ Backend vulnerabilities found (non-blocking)"
                                '''
                            }
                        }
                    }
                }
            }
        }
        
        stage('Build Docker Images') {
            steps {
                script {
                    echo 'Building Docker images locally for validation...'
                    sh '''
                        docker compose build --no-cache || {
                            echo "❌ Docker build failed"
                            exit 1
                        }
                        echo "✓ Docker images built successfully"
                    '''
                }
            }
            post {
                always {
                    script {
                        echo 'Cleaning up Docker images after validation...'
                        sh '''
                            # Remove all built images to free up space
                            docker compose down --rmi all --volumes --remove-orphans || true
                            docker system prune -af --volumes || true
                            echo "✓ Docker cleanup completed"
                        '''
                    }
                }
            }
        }
        
        stage('Check Ansible') {
            steps {
                script {
                    echo 'Checking Ansible installation...'
                    sh '''
                        # Ensure /usr/bin is in PATH for this script
                        export PATH="/usr/bin:/usr/local/bin:$PATH"
                        
                        # Check if ansible-playbook exists (try multiple methods)
                        if [ -f /usr/bin/ansible-playbook ]; then
                            ANSIBLE_CMD="/usr/bin/ansible-playbook"
                        elif command -v ansible-playbook &> /dev/null; then
                            ANSIBLE_CMD="ansible-playbook"
                        elif which ansible-playbook &> /dev/null; then
                            ANSIBLE_CMD=$(which ansible-playbook)
                        else
                            echo "❌ Ansible is not installed"
                            echo "Please install Ansible on Jenkins server:"
                            echo "  sudo apt update"
                            echo "  sudo apt install -y ansible"
                            exit 1
                        fi
                        
                        # Verify and show version
                        $ANSIBLE_CMD --version
                        echo "✓ Ansible is ready"
                    '''
                }
            }
        }
        
        stage('Bootstrap Server (Optional)') {
            when {
                expression { return params.RUN_SERVER_SETUP }
            }
            steps {
                script {
                    echo 'Running initial server setup on App EC2...'
                    sshagent(credentials: ['app-ec2-ssh-key']) {
                        sh '''
                            export ANSIBLE_HOST_KEY_CHECKING=False
                            export ANSIBLE_SSH_COMMON_ARGS='-o StrictHostKeyChecking=no'
                            ansible-playbook -i ${ANSIBLE_INVENTORY} ${ANSIBLE_SETUP_PLAYBOOK} --become -v
                        '''
                    }
                }
            }
        }

        stage('Setup Monitoring (Nagios)') {
            when {
                expression { return params.SETUP_MONITORING }
            }
            steps {
                script {
                    echo 'Setting up Nagios 4 Server and NRPE monitoring agent...'
                    sshagent(credentials: ['app-ec2-ssh-key']) {
                        sh '''
                            export ANSIBLE_HOST_KEY_CHECKING=False
                            export ANSIBLE_SSH_COMMON_ARGS='-o StrictHostKeyChecking=no'
                            if grep -q "<MONITORING_EC2_IP>" ${ANSIBLE_INVENTORY}; then
                                echo "❌ Please replace <MONITORING_EC2_IP> in ${ANSIBLE_INVENTORY} before running SETUP_MONITORING"
                                exit 1
                            fi
                            if [ -n "${NAGIOS_ADMIN_PASSWORD}" ]; then
                                export NAGIOS_ADMIN_PASSWORD="${NAGIOS_ADMIN_PASSWORD}"
                            fi
                            ansible-playbook -i ${ANSIBLE_INVENTORY} ${ANSIBLE_MONITORING_PLAYBOOK} --become -v
                        '''
                    }
                }
            }
        }

        stage('Schedule Nagios Downtime') {
            steps {
                script {
                    sshagent(credentials: ['app-ec2-ssh-key']) {
                        sh '''
                            MONITORING_HOST=$(awk '/^\\[monitoring\\]/{flag=1;next}/^\\[/{flag=0}flag && $0 !~ /^#/ && NF{print $1; exit}' ${ANSIBLE_INVENTORY})
                            if [ -z "$MONITORING_HOST" ] || [ "$MONITORING_HOST" = "<MONITORING_EC2_IP>" ]; then
                                echo "⚠ Monitoring host not configured in ${ANSIBLE_INVENTORY}; skipping Nagios downtime"
                                exit 0
                            fi

                            echo "Scheduling 5-minute Nagios maintenance downtime on ${MONITORING_HOST}..."
                            NOW=$(date +%s)
                            END=$((NOW + 300))
                            ssh -o StrictHostKeyChecking=no ubuntu@${MONITORING_HOST} "
                                if [ -p /var/lib/nagios4/rw/nagios.cmd ]; then
                                    echo \"[\${NOW}] SCHEDULE_HOST_DOWNTIME;aiinterview-app-1;\${NOW};\${END};1;0;300;Jenkins;Automated CI/CD deployment\" | sudo tee -a /var/lib/nagios4/rw/nagios.cmd >/dev/null
                                    echo \"[\${NOW}] SCHEDULE_HOST_SVC_DOWNTIME;aiinterview-app-1;\${NOW};\${END};1;0;300;Jenkins;Automated CI/CD deployment\" | sudo tee -a /var/lib/nagios4/rw/nagios.cmd >/dev/null
                                    echo '✓ Nagios downtime scheduled'
                                else
                                    echo '⚠ Nagios command pipe not found; skipping'
                                fi
                            " || echo "⚠ Could not schedule Nagios downtime (non-blocking)"
                        '''
                    }
                }
            }
        }

        stage('Deploy with Ansible') {
            steps {
                script {
                    echo 'Deploying application to server...'
                    sshagent(credentials: ['app-ec2-ssh-key']) {
                        sh '''
                            # Set up SSH for Ansible
                            export ANSIBLE_HOST_KEY_CHECKING=False
                            export ANSIBLE_SSH_COMMON_ARGS='-o StrictHostKeyChecking=no'
                            
                            # Verify inventory file exists
                            if [ ! -f ${ANSIBLE_INVENTORY} ]; then
                                echo "❌ Inventory file not found: ${ANSIBLE_INVENTORY}"
                                exit 1
                            fi
                            
                            # Verify playbook exists
                            if [ ! -f ${ANSIBLE_DEPLOY_PLAYBOOK} ]; then
                                echo "❌ Playbook not found: ${ANSIBLE_DEPLOY_PLAYBOOK}"
                                exit 1
                            fi
                            
                            # Run deployment
                            # The inventory.ini already specifies ansible_user=ubuntu
                            # The playbook uses become: true for sudo access
                            # sshagent automatically handles SSH key forwarding
                            ansible-playbook \
                                -i ${ANSIBLE_INVENTORY} \
                                ${ANSIBLE_DEPLOY_PLAYBOOK} \
                                --become \
                                -v
                            
                            if [ $? -eq 0 ]; then
                                echo "✓ Deployment completed successfully"
                            else
                                echo "❌ Deployment failed"
                                exit 1
                            fi
                        '''
                    }
                }
            }
        }
        
        stage('Verify Deployment') {
            steps {
                script {
                    echo 'Verifying deployment...'
                    sshagent(credentials: ['app-ec2-ssh-key']) {
                        sh '''
                            # Wait for containers to start
                            echo "Waiting for containers to start..."
                            sleep 20
                            
                            # Verify containers are running using Ansible
                            export ANSIBLE_HOST_KEY_CHECKING=False
                            export ANSIBLE_SSH_COMMON_ARGS='-o StrictHostKeyChecking=no'
                            
                            # Check container status
                            echo "Checking container status..."
                            ansible app \
                                -i ${ANSIBLE_INVENTORY} \
                                --become \
                                -m shell \
                                -a "cd /opt/app && docker compose ps" \
                                -u ubuntu

                            # Verify backend health endpoints & NRPE container check if installed
                            echo "Checking service health endpoints..."
                            ansible app \
                                -i ${ANSIBLE_INVENTORY} \
                                --become \
                                -m shell \
                                -a "curl -sf http://localhost:5000/health && echo '' && curl -sf http://localhost:8000/health && echo '' && if [ -x /usr/local/lib/nagios/plugins/check_docker_containers.sh ]; then /usr/local/lib/nagios/plugins/check_docker_containers.sh; fi" \
                                -u ubuntu
                            
                            echo "✓ Deployment verification completed"
                        '''
                    }
                }
            }
        }
    }
    
    post {
        always {
            script {
                echo 'Cleaning up...'
                sh '''
                    # Clean up Docker images to save space
                    docker system prune -f || true
                    echo "Cleanup completed"
                '''
            }
        }
        
        success {
            mail(
                to: 'suryansh1440@gmail.com',
                subject: "✅ SUCCESS: ${env.JOB_NAME} - Build #${env.BUILD_NUMBER}",
                body: "Job '${env.JOB_NAME}' (${env.BUILD_URL}) completed successfully. The application has been deployed to the server."
            )
        }
        
        failure {
            mail(
                to: 'suryansh1440@gmail.com',
                subject: "❌ FAILED: ${env.JOB_NAME} - Build #${env.BUILD_NUMBER}",
                body: "Job '${env.JOB_NAME}' (${env.BUILD_URL}) failed. Please check the build logs for details."
            )
        }
        
        unstable {
            mail(
                to: 'suryansh1440@gmail.com',
                subject: "⚠️ UNSTABLE: ${env.JOB_NAME} - Build #${env.BUILD_NUMBER}",
                body: "Job '${env.JOB_NAME}' (${env.BUILD_URL}) is unstable. The pipeline completed but with warnings or test failures."
            )
        }
    }
}

