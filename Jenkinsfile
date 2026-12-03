// Pipeline CI/CD GitOps : tests, qualité (SonarQube), images (build once), Nexus, version écrite dans Git → Argo CD déploie.
pipeline {
    agent any

    options {
        buildDiscarder(logRotator(numToKeepStr: '10'))
        disableConcurrentBuilds()
        timeout(time: 30, unit: 'MINUTES')
    }

    triggers {
        pollSCM('H/5 * * * *')
    }

    parameters {
        // Interrupteur de « chaos » : fait échouer le smoke test pour vérifier le rollback automatique
        booleanParam(name: 'SIMULER_ECHEC', defaultValue: false, description: 'Faire échouer le smoke test (test du rollback automatique)')
    }

    environment {
        // Tag traçable : numéro de build Jenkins + 7 premiers caractères du commit Git (ex. 1.0.47-8d08b28)
        // → depuis une image en production, on retrouve le build ET le code source exact.
        IMAGE_TAG = "1.0.${env.BUILD_NUMBER}-${env.GIT_COMMIT.substring(0, 7)}"
        // Étiquettes OCI standard, lisibles avec « docker inspect » (aussi par Nexus, Trivy, Argo CD…)
        OCI_LABELS = "--label org.opencontainers.image.revision=${env.GIT_COMMIT} --label org.opencontainers.image.version=${IMAGE_TAG} --label org.opencontainers.image.source=https://github.com/Mansourtaleb/portfolio"
        REGISTRY  = 'localhost:8083'
        // Registre public pour le cluster AKS (Azure ne peut pas joindre le Nexus local). Nom en minuscules obligatoire.
        GHCR      = 'ghcr.io/mansourtaleb'
        // Trivy épinglé par digest : on exécute exactement l'image vérifiée (un tag peut être déplacé)
        TRIVY     = 'aquasec/trivy:0.76.2@sha256:8f6bb947dbc528902e11f2f5be52f7b519f6a39d5d148f41166f2040499768fb'
    }

    stages {
      // Garde anti-boucle : le commit « deploy: … [skip ci] » écrit par Jenkins ne relance pas tout le pipeline
      stage('Garde GitOps') {
        steps {
          script {
            // On ne saute que les builds AUTOMATIQUES (pollSCM) dont TOUS les nouveaux commits sont [skip ci].
            // - Un build lancé à la main par un humain s'exécute toujours.
            // - Si un commit de développeur est arrivé avec un commit de Jenkins par-dessus, on construit.
            def lanceParUnHumain = !currentBuild.getBuildCauses('hudson.model.Cause$UserIdCause').isEmpty()
            def plage = env.GIT_PREVIOUS_COMMIT ? "${env.GIT_PREVIOUS_COMMIT}..HEAD" : '-1 HEAD'
            // nombre de nouveaux commits SANS [skip ci]
            def commitsDev = sh(script: "git log --format=%h --invert-grep --grep='\\[skip ci\\]' ${plage} | wc -l", returnStdout: true).trim()
            if (!lanceParUnHumain && commitsDev == '0') {
              env.SKIP_CI = 'true'
              currentBuild.result = 'NOT_BUILT'
              echo 'Commit de déploiement écrit par Jenkins : rien à construire.'
            }
          }
        }
      }

      // Backend et frontend sont indépendants : on les exécute en même temps
      stage('Build') {
       when { expression { env.SKIP_CI != 'true' } }
       failFast true   // si une branche échoue, on arrête l'autre tout de suite
       parallel {
        stage('Backend : tests + analyse') {
            agent {
                docker {
                    image 'eclipse-temurin:21-jdk'
                    args '-v maven-repo:/root/.m2 -v /var/run/docker.sock:/var/run/docker.sock -e TESTCONTAINERS_HOST_OVERRIDE=host.docker.internal'
                    reuseNode true
                }
            }
            steps {
                dir('backend') {
                    withSonarQubeEnv('sonarqube') {
                        sh 'chmod +x mvnw && ./mvnw -B -s ../infra/maven/settings.xml verify org.sonarsource.scanner.maven:sonar-maven-plugin:sonar -Dsonar.projectKey=portfolio-api -Dsonar.projectName=portfolio-api -Dsonar.host.url=$SONAR_HOST_URL -Dsonar.token=$SONAR_AUTH_TOKEN'
                    }
                }
            }
            post {
                always {
                    junit allowEmptyResults: true, testResults: 'backend/target/surefire-reports/*.xml'
                }
            }
        }

        stage('Frontend : build') {
            agent {
                docker {
                    image 'portfolio-node-agent:22-npm11.6.2'  // agent préparé : versions figées
                    args '-v npm-cache:/root/.npm -v sonar-cache:/root/.sonar'   // sonar-cache : Java et moteur du scanner téléchargés une seule fois
                    reuseNode true
                }
            }
            steps {
                dir('frontend') {
                    // Cache : on ne réinstalle les paquets que si package-lock.json a changé
                    sh '''
                        H=$(sha256sum package-lock.json | cut -d' ' -f1)
                        if [ -f node_modules/.lock-hash ] && [ "$(cat node_modules/.lock-hash)" = "$H" ]; then
                            echo "package-lock.json inchangé : node_modules réutilisé (npm ci sauté)"
                        else
                            npm ci --prefer-offline --no-audit --no-fund
                            echo "$H" > node_modules/.lock-hash
                        fi
                        npx ng lint                            # analyse statique (ESLint) : le contrôle le moins cher, en premier
                        npx ng test --watch=false --coverage   # tests unitaires (Vitest) + couverture lcov
                    '''
                    // Analyse SonarQube du frontend (projet portfolio-web). Hors withSonarQubeEnv, volontairement :
                    // l'étape « Quality Gate » attend ainsi toujours l'analyse du backend, sans ambiguïté entre
                    // les deux branches parallèles. Le scanner attend lui-même le Quality Gate du frontend
                    // (sonar.qualitygate.wait) et fait échouer le build s'il est rouge.
                    withCredentials([string(credentialsId: 'sonar-token', variable: 'SONAR_TOKEN')]) {
                        sh 'npx sonar-scanner-npm -Dsonar.host.url=http://host.docker.internal:9000 -Dsonar.qualitygate.wait=true -Dsonar.qualitygate.timeout=300'
                    }
                    sh 'npx ng build --configuration production'
                }
            }
        }
       }
      }

        stage('Quality Gate') {
            when { expression { env.SKIP_CI != 'true' } }
            steps {
                timeout(time: 5, unit: 'MINUTES') {
                    waitForQualityGate abortPipeline: true
                }
            }
        }

        stage('Images Docker') {
            when { expression { env.SKIP_CI != 'true' } }
            steps {
                // title / description / created : sinon l'image garde ceux hérités de l'image de base (« ubuntu »…)
                // \$(date …) : calculé par le shell au moment du build (le \ empêche Groovy de l'interpréter)
                sh "docker build ${OCI_LABELS} --label org.opencontainers.image.created=\$(date -u +%Y-%m-%dT%H:%M:%SZ) --label org.opencontainers.image.title=portfolio-api --label org.opencontainers.image.description='API Spring Boot du portfolio' -f backend/Dockerfile.ci -t ${REGISTRY}/portfolio-api:${IMAGE_TAG} backend/target"
                sh 'cp frontend/nginx.conf frontend/dist/frontend/nginx.conf'
                sh "docker build ${OCI_LABELS} --label org.opencontainers.image.created=\$(date -u +%Y-%m-%dT%H:%M:%SZ) --label org.opencontainers.image.title=portfolio-web --label org.opencontainers.image.description='Site Angular du portfolio (nginx)' -f frontend/Dockerfile.ci -t ${REGISTRY}/portfolio-web:${IMAGE_TAG} frontend/dist/frontend"
            }
        }

        // Sécurité des images : une image avec une faille CRITICAL corrigeable ne part jamais dans Nexus
        stage('Scan sécurité (Trivy)') {
            when { expression { env.SKIP_CI != 'true' } }
            steps {
                script {
                    // trivy-cache : volume Docker, la base des failles n'est pas retéléchargée à chaque build
                    def trivy = "docker run --rm -v /var/run/docker.sock:/var/run/docker.sock -v trivy-cache:/root/.cache ${TRIVY} image --timeout 15m --skip-version-check --scanners vuln,secret"
                    for (img in ['portfolio-api', 'portfolio-web']) {
                        // 1) Rapport HIGH + CRITICAL dans le log, pour information (ne bloque pas)
                        sh "${trivy} --severity HIGH,CRITICAL --exit-code 0 ${REGISTRY}/${img}:${IMAGE_TAG}"
                        // 2) Blocage : CRITICAL pour lesquelles un correctif existe (--ignore-unfixed)
                        sh "${trivy} --skip-db-update --quiet --severity CRITICAL --ignore-unfixed --exit-code 1 ${REGISTRY}/${img}:${IMAGE_TAG}"
                    }
                }
            }
            post {
                // image refusée : on ne la garde pas sur le disque
                failure { sh "docker rmi ${REGISTRY}/portfolio-api:${IMAGE_TAG} ${REGISTRY}/portfolio-web:${IMAGE_TAG} || true" }
            }
        }

        stage('Publication Nexus') {
            when { expression { env.SKIP_CI != 'true' } }
            steps {
                withCredentials([usernamePassword(credentialsId: 'nexus-docker', usernameVariable: 'NEXUS_USER', passwordVariable: 'NEXUS_PASS')]) {
                    // 3 tentatives : absorbe un Nexus lent ou un raté réseau ponctuel
                    retry(3) {
                        sh 'echo "$NEXUS_PASS" | docker login $REGISTRY -u "$NEXUS_USER" --password-stdin'
                        sh "docker push ${REGISTRY}/portfolio-api:${IMAGE_TAG}"
                        sh "docker push ${REGISTRY}/portfolio-web:${IMAGE_TAG}"
                    }
                }
            }
            post {
                always {
                    sh 'docker logout $REGISTRY || true'
                    // (les images locales sont supprimées après la publication GHCR)
                }
            }
        }

        // Même image (même digest), seconde adresse : GHCR, accessible depuis AKS. Build once, publish twice.
        stage('Publication GHCR') {
            when { expression { env.SKIP_CI != 'true' } }
            steps {
                withCredentials([usernamePassword(credentialsId: 'ghcr-push', usernameVariable: 'GHCR_USER', passwordVariable: 'GHCR_TOKEN')]) {
                    retry(3) {
                        sh 'echo "$GHCR_TOKEN" | docker login ghcr.io -u "$GHCR_USER" --password-stdin'
                        script {
                            for (img in ['portfolio-api', 'portfolio-web']) {
                                sh "docker tag ${REGISTRY}/${img}:${IMAGE_TAG} ${GHCR}/${img}:${IMAGE_TAG}"
                                sh "docker push ${GHCR}/${img}:${IMAGE_TAG}"
                            }
                        }
                    }
                }
            }
            post {
                always {
                    sh 'docker logout ghcr.io || true'
                    sh "docker rmi ${GHCR}/portfolio-api:${IMAGE_TAG} ${GHCR}/portfolio-web:${IMAGE_TAG} ${REGISTRY}/portfolio-api:${IMAGE_TAG} ${REGISTRY}/portfolio-web:${IMAGE_TAG} || true"
                }
            }
        }

        // CD GitOps : Jenkins ne touche plus au cluster, il écrit la nouvelle version dans Git.
        // Argo CD voit le commit et synchronise le cluster.
        stage('GitOps : version dans Git') {
            when { expression { env.SKIP_CI != 'true' } }
            steps {
                withCredentials([usernamePassword(credentialsId: 'github-push', usernameVariable: 'GH_USER', passwordVariable: 'GH_TOKEN')]) {
                    sh '''
                        git config user.name "Jenkins CI"
                        git config user.email "jenkins@portfolio.local"
                        git fetch origin main
                        git checkout -B main origin/main
                        sed -i "s/^  tag: .*/  tag: \\"${IMAGE_TAG}\\"   # mis à jour par Jenkins à chaque build (GitOps)/" helm/portfolio/values.yaml
                        git add helm/portfolio/values.yaml
                        git commit -m "deploy: portfolio ${IMAGE_TAG} [skip ci]"
                        # le jeton est masqué dans les logs Jenkins et n'est pas enregistré dans .git/config
                        git push "https://${GH_USER}:${GH_TOKEN}@github.com/Mansourtaleb/portfolio.git" HEAD:main
                    '''
                    // on retient le commit de déploiement : c'est lui qu'on annulera si la suite échoue
                    script { env.DEPLOY_SHA = sh(script: 'git rev-parse HEAD', returnStdout: true).trim() }
                }
            }
        }

        // Jenkins attend qu'Argo CD ait déployé la nouvelle version (lecture seule sur le cluster)
        stage('Attente Argo CD') {
            when { expression { env.SKIP_CI != 'true' } }
            steps {
                withCredentials([file(credentialsId: 'kubeconfig-kind', variable: 'KUBECONFIG')]) {
                    // Demande à Argo CD de relire Git tout de suite (au lieu d'attendre son cycle de 60 s)
                    sh 'kubectl annotate application portfolio -n argocd argocd.argoproj.io/refresh=normal --overwrite'
                    timeout(time: 10, unit: 'MINUTES') {
                        // script { } : une expression Groovy (== 0) n'est pas une « étape » déclarative
                        script {
                            waitUntil(initialRecurrencePeriod: 15000) {
                                sh(script: "kubectl get deploy api web -n portfolio -o jsonpath='{.items[*].spec.template.spec.containers[0].image}' | tr ' ' '\\n' | grep -c ':${IMAGE_TAG}' | grep -q 2", returnStatus: true) == 0
                            }
                        }
                    }
                    sh 'kubectl rollout status deploy/api -n portfolio --timeout=5m'
                    sh 'kubectl rollout status deploy/web -n portfolio --timeout=5m'
                }
            }
        }

        // Test de fumée : le site répond-il vraiment après le déploiement ?
        stage('Smoke test') {
            when { expression { env.SKIP_CI != 'true' } }
            steps {
                script {
                    def chemin = params.SIMULER_ECHEC ? '/api/public/n-existe-pas' : '/api/public/portfolio'
                    retry(5) {
                        sleep 5
                        sh "curl -fsS -o /dev/null http://host.docker.internal:8088${chemin}"
                    }
                }
            }
        }
    }

    post {
        success { echo "✅ Version ${IMAGE_TAG} publiée dans Nexus, écrite dans Git et déployée par Argo CD" }
        failure { echo "❌ Build en échec : regarde l'étape rouge" }
        // Rollback automatique : si la version a été écrite dans Git mais que le déploiement
        // ou le smoke test échoue, on annule le commit → Argo CD remet la version précédente.
        unsuccessful {
            script {
                if (env.DEPLOY_SHA) {
                    echo "↩️ Rollback automatique : annulation du commit ${env.DEPLOY_SHA}"
                    withCredentials([usernamePassword(credentialsId: 'github-push', usernameVariable: 'GH_USER', passwordVariable: 'GH_TOKEN')]) {
                        // le message du revert reprend « … [skip ci] » : la garde empêche un nouveau build
                        sh '''
                            git fetch origin main
                            git checkout -B main origin/main
                            git revert --no-edit "$DEPLOY_SHA"
                            git push "https://${GH_USER}:${GH_TOKEN}@github.com/Mansourtaleb/portfolio.git" HEAD:main
                        '''
                    }
                    // le retour arrière est appliqué tout de suite par Argo CD
                    withCredentials([file(credentialsId: 'kubeconfig-kind', variable: 'KUBECONFIG')]) {
                        sh 'kubectl annotate application portfolio -n argocd argocd.argoproj.io/refresh=normal --overwrite || true'
                    }
                }
            }
        }
    }
}
