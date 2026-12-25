pipeline {
    agent any
    triggers { githubPush() }
    options { disableConcurrentBuilds() }
    environment {
        IMAGE = 'fizzahfarooq/civicai'
        KUBECONFIG = '/var/lib/jenkins/.kube/config'
    }
    stages {
        stage('Choose alert receiver') {
            steps {
                // MY_EMAIL, MY_GITHUB and EVALUATOR_EMAIL are Jenkins global variables,
                // so no address is written in this repository.
                sh '''
                    AUTHOR=$(git log -1 --pretty=%ae)
                    case "$AUTHOR" in
                        "$MY_EMAIL"|*"$MY_GITHUB"@users.noreply.github.com) TO="$MY_EMAIL" ;;
                        *) TO="${EVALUATOR_EMAIL:-$MY_EMAIL}" ;;
                    esac
                    /opt/monitoring/set-receiver.sh "$TO"
                '''
            }
        }
        stage('Build and push') {
            steps {
                withCredentials([usernamePassword(credentialsId: 'dockerhub',
                        usernameVariable: 'DU', passwordVariable: 'DP')]) {
                    sh '''
                        echo "Delay in this commit: $(cat RESPONSE_DELAY)"
                        docker build -t "$IMAGE:a4-$BUILD_NUMBER" .
                        echo "$DP" | docker login -u "$DU" --password-stdin
                        docker push "$IMAGE:a4-$BUILD_NUMBER"
                    '''
                }
            }
        }
        stage('Deploy') {
            steps {
                sh '''
                    kubectl set image deployment/web web="$IMAGE:a4-$BUILD_NUMBER"
                    kubectl rollout status deployment/web --timeout=180s
                '''
            }
        }
    }
}
