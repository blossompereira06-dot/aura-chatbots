# AURA Owner Console (frontend)

React + Vite + Tailwind. Owner console with a Finance / Stock & suppliers assistant, plus `ManagerChat` and `CustomerChat` components.

    npm install
    copy .env.example .env      (Mac/Linux: cp .env.example .env)
    npm run dev                 -> http://localhost:5173

The console currently shows built-in demo numbers (src/admin/data.js). The chat talks to the backend in ../backend.
To combine with the team's ERP later, copy `src/admin` and `src/chatbot` into their app (see ../INTEGRATION_CONTEXT.md).
