import pandas as pd
from sklearn.ensemble import RandomForestClassifier
from sklearn.model_selection import train_test_split
import joblib
import os

def train_model():
    data_path = '../data/arbitrage_signals.csv'
    if not os.path.exists(data_path):
        print("Error: arbitrage_signals.csv not found.")
        return

    # Load dataset
    df = pd.read_csv(data_path)
    
    if len(df) < 100:
        print(f"Dataset too small ({len(df)} rows). Waiting for more data...")
        return

    # Features: gas_price, uni_out, sushi_out, net_profit
    X = df[['gas_price_gwei', 'uni_expected_out', 'sushi_expected_out', 'net_profit_eth']]
    y = df['is_profitable']

    # Split and Train
    X_train, X_test, y_train, y_test = train_test_split(X, y, test_size=0.2, random_state=42)
    
    clf = RandomForestClassifier(n_estimators=100, random_state=42)
    clf.fit(X_train, y_train)

    # Save model
    joblib.dump(clf, 'arbitrage_model.joblib')
    accuracy = clf.score(X_test, y_test)
    print(f"Model trained and saved as arbitrage_model.joblib")
    print(f"Model Accuracy Score: {accuracy:.4f}")

if __name__ == "__main__":
    train_model()
