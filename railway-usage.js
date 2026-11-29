"use strict";

const fs = require("node:fs");

const API_URL = "https://backboard.railway.com/graphql/v2";
const TOKEN_FILE = "/run/railway-api-token";
const QUERY = `
  query AccountCredits {
    me {
      workspaces {
        id
        name
        customer {
          remainingUsageCreditBalance
        }
      }
    }
  }
`;

function getToken() {
  const envToken = process.env.RAILWAY_API_TOKEN?.trim();
  if (envToken) return envToken;

  try {
    return fs.readFileSync(TOKEN_FILE, "utf8").trim();
  } catch {
    return "";
  }
}

function formatUsd(amount) {
  return `USD ${new Intl.NumberFormat("en-US", {
    minimumFractionDigits: 2,
    maximumFractionDigits: 2,
  }).format(Number(amount))}`;
}

async function main() {
  const args = process.argv.slice(2);
  if (args.includes("--help") || args.includes("-h")) {
    console.log("Pemakaian: usage");
    console.log("Menampilkan sisa credit pemakaian Railway.");
    return;
  }
  if (args.length > 0) {
    console.error("Usage: usage [--help]");
    process.exitCode = 2;
    return;
  }

  const token = getToken();
  if (!token) {
    throw new Error(
      "Token tidak ditemukan. Tambahkan Railway Account token sebagai variable RAILWAY_API_TOKEN lalu redeploy."
    );
  }

  const response = await fetch(API_URL, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${token}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({ query: QUERY }),
  });

  let payload;
  try {
    payload = await response.json();
  } catch {
    throw new Error(`Railway API mengembalikan respons tidak valid (HTTP ${response.status}).`);
  }

  if (!response.ok || payload.errors?.length) {
    const details = payload.errors?.map((error) => error.message).join("; ");
    if (/not authorized|unauthorized/i.test(details ?? "")) {
      throw new Error(
        "Token ditolak. Gunakan Account token Railway (bukan Project token) dan pastikan token masih aktif."
      );
    }
    throw new Error(details || `Railway API gagal (HTTP ${response.status}).`);
  }

  const workspaces = payload.data?.me?.workspaces ?? [];
  if (workspaces.length === 0) {
    console.log("Token ini tidak memiliki workspace yang dapat dibaca.");
    return;
  }

  let total = 0;
  console.log("Railway — sisa usage credits");
  for (const workspace of workspaces) {
    const balance = Number(workspace.customer.remainingUsageCreditBalance);
    total += balance;
    console.log(`${workspace.name}: ${formatUsd(balance)}`);
  }
  console.log("--------------------------------");
  console.log(`Total seluruh workspace yang dapat dibaca: ${formatUsd(total)}`);
}

main().catch((error) => {
  console.error(`usage: ${error.message}`);
  process.exitCode = 1;
});
