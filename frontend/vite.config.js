import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'

// base '/' = served from the site root (Vercel, localhost). Rhea's ERP uses '/aura-erp/' because it lives on GitHub Pages.
export default defineConfig({
  plugins: [react()],
  base: '/',
})
