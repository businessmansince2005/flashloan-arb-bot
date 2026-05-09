const { spawn } = require('child_process');
const path = require('path');

/**
 * Bridge script to connect Node.js monitoring/execution logic with Python ML predictions.
 */

async function getPrediction(data) {
    return new Promise((resolve, reject) => {
        const pythonProcess = spawn(
            path.join(__dirname, '../ml_models/venv/bin/python'),
            [path.join(__dirname, '../ml_models/predict.py')]
        );

        let result = '';
        let error = '';

        // Send JSON data to Python's stdin
        pythonProcess.stdin.write(JSON.stringify(data));
        pythonProcess.stdin.end();

        // Collect output
        pythonProcess.stdout.on('data', (data) => {
            result += data.toString();
        });

        pythonProcess.stderr.on('data', (data) => {
            error += data.toString();
        });

        pythonProcess.on('close', (code) => {
            if (code !== 0) {
                reject(new Error(`Python process exited with code ${code}: ${error}`));
                return;
            }
            try {
                resolve(JSON.parse(result));
            } catch (err) {
                reject(new Error(`Failed to parse Python output: ${result}`));
            }
        });
    });
}

// Example usage:
// (async () => {
//     const inputData = [25.5, 40.5, 39.8, -0.02]; // [gas_price_gwei, uni_expected_out, sushi_expected_out, net_profit_eth]
//     const prediction = await getPrediction(inputData);
//     console.log('ML Prediction:', prediction);
// })();

module.exports = { getPrediction };
