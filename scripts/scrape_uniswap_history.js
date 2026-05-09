const axios = require('axios');
const fs = require('fs');
const path = require('path');
require("dotenv").config();

// Using the Messari Uniswap V3 subgraph (more robust for historical data)
const UNISWAP_SUBGRAPH_URL = "https://api.thegraph.com/subgraphs/name/messari/uniswap-v3-ethereum";

// USDC/WETH Pool on Mainnet
const POOL_ADDRESS = "0x88e6A0c2dE84E96Ceb8d41806d6B3B87a56cEe11"; 

const query = `
  query getPoolDayDatas($poolAddress: String!, $skip: Int!) {
    poolDayDatas(
      first: 1000,
      skip: $skip,
      orderBy: date,
      orderDirection: asc,
      where: { pool: $poolAddress }
    ) {
      date
      liquidity
      high
      low
      open
      close
      sqrtPrice
      token0Price
      token1Price
      volumeUSD
      feesUSD
      txCount
    }
  }
`;

async function scrapeUniswapHistory() {
    let allData = [];
    let skip = 0;
    let hasMore = true;

    console.log("Starting Uniswap V3 historical data scrape...");

    while (hasMore) {
        try {
            const response = await axios.post(UNISWAP_SUBGRAPH_URL, {
                query,
                variables: {
                    poolAddress: POOL_ADDRESS.toLowerCase(),
                    skip: skip
                }
            }, {
                maxRedirects: 0 // Disable redirects to inspect initial response
            });

            const data = response.data.data;

            if (data.poolDayDatas && data.poolDayDatas.length > 0) {
                allData = allData.concat(data.poolDayDatas);
                skip += data.poolDayDatas.length;
                console.log(`Fetched ${allData.length} records...`);
            } else {
                hasMore = false;
            }
        } catch (error) {
            if (error.response && error.response.status === 302) {
                console.error(`Redirect detected to: ${error.response.headers.location}`);
            } else {
                console.error("Error fetching data from subgraph:", error);
            }
            hasMore = false;
        }
    }

    const outputPath = path.join(__dirname, '../data/uniswap_history.json');
    fs.writeFileSync(outputPath, JSON.stringify(allData, null, 2));
    console.log(`Scraping complete. Data saved to ${outputPath}`);
}

scrapeUniswapHistory().catch(error => {
    console.error("Scraper failed:", error);
    process.exit(1);
});
