import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'
import iconStudio from './studio/vite-plugin.js'

export default defineConfig({
  // iconStudio: dev only, saves icons from http://localhost:5173/studio/
  plugins: [react(), iconStudio()],
  server: {
    port: 5173
  }
})
