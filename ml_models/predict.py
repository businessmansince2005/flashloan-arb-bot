import sys
import pandas as pd
import joblib
import json
import os

def predict():
    # Expecting input as JSON string: [gas_price, uni_out, sushi_out, net_profit]
    try:
        input_data = json.loads(sys.stdin.read())
        
        model_path = os.path.join(os.path.dirname(__file__), 'arbitrage_model.joblib')
        if not os.path.exists(model_path):
            print(json.dumps({"error": "Model not found. Train the model first."}))
            return

        # Load model
        clf = joblib.load(model_path)
        
        # Prepare input for prediction
        # Input format: [gas_price_gwei, uni_expected_out, sushi_expected_out, net_profit_eth]
        df_input = pd.DataFrame([input_data], columns=['gas_price_gwei', 'uni_expected_out', 'sushi_expected_out', 'net_profit_eth'])
        
        # Predict
        prediction = clf.predict(df_input)[0]
        probability = clf.predict_proba(df_input)[0][1] # Probability of being profitable (class 1)

        result = {
            "is_profitable_prediction": bool(prediction),
            "confidence": float(probability)
        }
        
        print(json.dumps(result))

    except Exception as e:
        print(json.dumps({"error": str(e)}))

if __name__ == "__main__":
    predict()
