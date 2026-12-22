# Secrets and credentials
**/.env
**/.env.*
!**/.env.example
!**/.env.sample
**/secrets/**
**/*.pem
**/*.key
**/*.p12
**/*.pfx

# Generated / binary (no value in context)
**/node_modules/**
**/.next/**
**/dist/**
**/build/**
**/__pycache__/**
**/.venv/**
# Lockfiles: huge, and zero value in context
**/*.lock
**/*.sum
**/package-lock.json
**/pnpm-lock.yaml
**/npm-shrinkwrap.json

# Assets (no value in AI context)
**/public/images/**
**/public/fonts/**
**/*.svg
**/*.png
**/*.jpg
**/*.jpeg
**/*.gif
**/*.woff*
**/*.ttf

# Database state
**/*.db
**/*.sqlite

# IDE and OS
**/.idea/**
**/.vscode/**
**/.DS_Store
